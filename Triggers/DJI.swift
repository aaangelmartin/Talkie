import Contracts
import CoreBluetooth
import IOBluetooth

@MainActor public final class DJITrigger: RemoteTrigger {
  private var transport: Connection?
  private var retry: Task<Void, Never>?
  private var emit: Sink<Gesture>?
  private var stream: ButtonStream?
  private var epoch: UInt64 = 0
  public let backend: DJIBackend
  public var enabled = false {
    didSet { if enabled != oldValue { reset(); connect() } }
  }
  public private(set) var connected = false {
    didSet { if connected != oldValue { onConnection?(connected) } }
  }
  public var onConnection: Sink<Bool>?
  /// True while the paired mic is connected to the Mac and its button channel does not open.
  public var onBlocked: Sink<Bool>?
  public private(set) var blocked = false {
    didSet { if blocked != oldValue { onBlocked?(blocked) } }
  }
  public private(set) var duplicates = 0
  /// Whether the Mac can record from the Bluetooth device with this address. After the microphone has
  /// been in linking mode, macOS keeps telling an app that was already open that it is not connected.
  public var isHeard: @MainActor (String) -> Bool = { _ in false }
  /// Audio inputs are called "EC-72-F7-00-00-00:input" and Bluetooth devices "ec-72-f7-00-00-00".
  public nonisolated static func input(_ uid: String, belongsTo address: String) -> Bool {
    !address.isEmpty && uid.lowercased().hasPrefix(address.lowercased() + ":")
  }

  public init(backend: DJIBackend = .rfcomm) { self.backend = backend }
  public func start(_ emit: @escaping Sink<Gesture>) throws {
    stop()
    self.emit = emit
    connect()
  }
  public func stop() { emit = nil; reset() }
  isolated deinit { transport?.close(); retry?.cancel() }

  private func reset() {
    retry?.cancel()
    retry = nil
    let previous = transport
    transport = nil
    stream = nil
    previous?.close()
    connected = false
  }
  private func connect() {
    guard enabled, emit != nil, transport == nil else { return }
    let next = Connection(self)
    transport = next
    next.open(backend)
  }
  fileprivate func lost(_ source: Connection) {
    guard source === transport else { return }
    reset()
    retry = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(2)) } catch { return }
      self?.connect()
    }
  }
  fileprivate func block(_ source: Connection, _ value: Bool) {
    if source === transport, !connected { blocked = value }
  }
  fileprivate func ready(_ source: Connection) {
    guard source === transport, !connected else { return }
    blocked = false
    epoch &+= 1
    stream = ButtonStream(backend, epoch: epoch)
    emit?(.connected(epoch))
    if source === transport { connected = true }
  }
  fileprivate func received(_ bytes: [UInt8], from source: Connection, at ms: Int) {
    guard source === transport, connected, var parser = stream else { return }
    let before = parser.duplicates
    let events = parser.feed(bytes, epoch: epoch, ms: ms, now: uptimeMS)
    duplicates += parser.duplicates - before
    stream = parser
    for event in events where source === transport { emit?(event) }
  }
}

private var uptimeMS: Int { Int(ProcessInfo.processInfo.systemUptime * 1000) }

// Each attempt has a distinct delegate. Both transports deliver on the main run loop.
@MainActor private final class Connection: NSObject, @preconcurrency IOBluetoothRFCOMMChannelDelegate,
  @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
  weak var owner: DJITrigger?
  var channel: IOBluetoothRFCOMMChannel?
  var manager: CBCentralManager?
  var peripheral: CBPeripheral?
  var timeout: Task<Void, Never>?
  init(_ owner: DJITrigger) { self.owner = owner }

  func open(_ backend: DJIBackend) {
    timeout = Task { [weak self] in
      do {
        if backend == .rfcomm {
          try await Task.sleep(for: .seconds(3))
          if let self { self.owner?.block(self, true) }
        }
        try await Task.sleep(for: .seconds(backend == .rfcomm ? 3 : 15))
      } catch { return }
      self?.fail()
    }
    if backend == .ble {
      manager = CBCentralManager(delegate: self, queue: .main)
      return
    }
    let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).filter {
      Self.matches($0.name) && ($0.isConnected() || owner?.isHeard($0.addressString ?? "") == true)
    }
    if devices.isEmpty { owner?.block(self, false) }
    guard devices.count == 1 else { fail(); return }
    // Asking for a connection that already exists brings what macOS tells this app up to date.
    if devices[0].isConnected() || devices[0].openConnection(self) != kIOReturnSuccess { openButtons(devices[0]) }
  }
  @objc func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
    if let device, owner != nil, channel == nil { openButtons(device) }
  }
  private func openButtons(_ device: IOBluetoothDevice) {
    guard device.openRFCOMMChannelAsync(&channel, withChannelID: 12, delegate: self) == kIOReturnSuccess,
      channel != nil else { fail(); return }
  }
  static func matches(_ name: String?) -> Bool {
    name?.lowercased().hasPrefix("dji mic 3 tx") == true
  }
  func close() {
    timeout?.cancel()
    owner = nil
    channel?.setDelegate(nil)
    channel?.close()
    channel = nil
    manager?.delegate = nil
    manager?.stopScan()
    peripheral?.delegate = nil
    if let peripheral { manager?.cancelPeripheralConnection(peripheral) }
    peripheral = nil
    manager = nil
  }
  func fail() { owner?.lost(self) }
  func ready() { timeout?.cancel(); owner?.ready(self) }
  func rfcommChannelOpenComplete(_ ch: IOBluetoothRFCOMMChannel!, status result: IOReturn) {
    guard let ch, ch === channel else { return }
    if result == kIOReturnSuccess && ch.isOpen() { ready() } else { fail() }
  }
  func rfcommChannelClosed(_ ch: IOBluetoothRFCOMMChannel!) {
    if ch === channel { fail() }
  }
  func rfcommChannelData(_ ch: IOBluetoothRFCOMMChannel!, data ptr: UnsafeMutableRawPointer!,
                         length: Int) {
    let ms = uptimeMS
    guard let ch, ch === channel, ch.isOpen(), let ptr, (1...65536).contains(length) else { return }
    owner?.received(Array(UnsafeRawBufferPointer(start: ptr, count: length)), from: self, at: ms)
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    guard central === manager else { return }
    if central.state == .poweredOn {
      central.scanForPeripherals(withServices: nil)
    } else if central.state != .unknown { fail() }
  }
  func centralManager(_ central: CBCentralManager, didDiscover device: CBPeripheral,
                      advertisementData: [String: Any], rssi RSSI: NSNumber) {
    guard central === manager, peripheral == nil,
      Self.matches(advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? device.name)
    else { return }
    central.stopScan()
    peripheral = device
    device.delegate = self
    central.connect(device)
  }
  func centralManager(_ central: CBCentralManager, didConnect device: CBPeripheral) {
    if device === peripheral { device.discoverServices([CBUUID(string: "FFF0")]) }
  }
  func centralManager(_ central: CBCentralManager, didFailToConnect device: CBPeripheral,
                      error: Error?) { if device === peripheral { fail() } }
  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral device: CBPeripheral,
                      error: Error?) { if device === peripheral { fail() } }
  func peripheral(_ device: CBPeripheral, didDiscoverServices error: Error?) {
    guard device === peripheral, error == nil,
      let service = device.services?.first(where: { $0.uuid == CBUUID(string: "FFF0") })
    else { fail(); return }
    device.discoverCharacteristics([CBUUID(string: "FFF4")], for: service)
  }
  func peripheral(_ device: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                  error: Error?) {
    guard device === peripheral, error == nil,
      let c = service.characteristics?.first(where: { $0.uuid == CBUUID(string: "FFF4") })
    else { fail(); return }
    device.setNotifyValue(true, for: c)
  }
  func peripheral(_ device: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic,
                  error: Error?) {
    guard device === peripheral, error == nil, c.isNotifying else { fail(); return }
    ready()
  }
  func peripheral(_ device: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
    let ms = uptimeMS
    guard device === peripheral, c.uuid == CBUUID(string: "FFF4"), error == nil,
      let data = c.value else { return }
    owner?.received(Array(data), from: self, at: ms)
  }
}
