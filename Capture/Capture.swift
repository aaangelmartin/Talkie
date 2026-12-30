import AppKit
import AVFoundation
import Contracts

// The timer and the final synchronous drain run on the same queue.
private final class Drain: @unchecked Sendable {
  let queue = DispatchQueue(label: "Talkie.PCM", qos: .userInitiated)
  let writer: PCMWriter, ring: InputRing
  let timer: DispatchSourceTimer
  private var failed = false
  private var lastInput = DispatchTime.now().uptimeNanoseconds
  init(_ writer: PCMWriter, _ ring: InputRing) {
    self.writer = writer
    self.ring = ring
    timer = DispatchSource.makeTimerSource(queue: queue)
  }
  private func consume() throws {
    try ring.drain { data, frames in
      try writer.append(data, frames: frames)
      lastInput = DispatchTime.now().uptimeNanoseconds
    }
  }
  func start(_ emit: @escaping Sink<RecordingEvent>) {
    timer.schedule(deadline: .now(), repeating: .milliseconds(10), leeway: .milliseconds(1))
    timer.setEventHandler { [weak self] in
      guard let self, !failed else { return }
      do {
        try consume()
        let now = DispatchTime.now().uptimeNanoseconds
        if let level = writer.level(at: now) {
          DispatchQueue.main.async { emit(.level(self.writer.id, level)) }
        }
        if let audio = try writer.commit(at: now) {
          DispatchQueue.main.async { emit(.committed(audio)) }
        }
        if ring.failed.load(ordering: .acquiring) || now - lastInput > 3_000_000_000 {
          failed = true
        }
      } catch { failed = true }
      if failed { DispatchQueue.main.async { emit(.interrupted(self.writer.id)) } }
    }
    timer.resume()
  }
  func finish(interrupted: Bool) -> Audio {
    timer.cancel()
    return queue.sync {
      if !failed {
        do { try consume() } catch { failed = true }
      }
      return writer.finish(incomplete: interrupted || failed || ring.failed.load(ordering: .acquiring))
    }
  }
}

@MainActor public final class DefaultRecorder: InputRecorder {
  private let directory: URL
  private var input: HALInput?
  private var drain: Drain?
  private var listeners = [Listener]()
  private var sleep: NSObjectProtocol?
  private var partial: Audio?
  public var microphoneUID: String?
  public private(set) var ready = false

  public init(directory: URL, microphoneUID: String? = nil) {
    self.directory = directory
    self.microphoneUID = microphoneUID
  }
  isolated deinit { _ = finish() }

  public func start(_ id: UUID, emit: @escaping Sink<RecordingEvent>) throws {
    guard input == nil, partial == nil,
          AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    else { throw CocoaError(.fileReadNoPermission) }
    let device = try Microphone.resolve(microphoneUID)
    let source = try HALInput(device)
    let writer = try PCMWriter(id, file: directory.appendingPathComponent(id.uuidString + ".pcm"),
      rate: source.rate, channels: source.ring.channels, now: DispatchTime.now().uptimeNanoseconds)
    let pump = Drain(writer, source.ring)
    input = source
    drain = pump
    let interrupt: @MainActor @Sendable () -> Void = { [weak self, weak pump] in
      guard let self, let pump, self.drain === pump else { return }
      self.partial = self.close(interrupted: true)
      emit(.interrupted(id))
    }
    pump.start { [weak self, weak pump] event in
      guard let self, let pump, self.drain === pump else { return }
      if case .interrupted = event { interrupt(); return }
      if case .level(_, let value) = event, value > 0 { self.ready = true }
      emit(event)
    }
    do {
      var properties = [
        (device, address(kAudioDevicePropertyDeviceIsAlive)),
        (device, address(kAudioDevicePropertyNominalSampleRate)),
        (device, address(kAudioDevicePropertyStreamConfiguration, input: true)),
        (device, address(kAudioDevicePropertyStreamFormat, input: true)),
      ]
      if microphoneUID == nil {
        properties.append((systemID, address(kAudioHardwarePropertyDefaultInputDevice)))
      }
      listeners = try properties.map { device, key in
        try Listener(device, key) { _, _ in MainActor.assumeIsolated { interrupt() } }
      }
      sleep = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
      ) { _ in MainActor.assumeIsolated { interrupt() } }
      try check(AudioOutputUnitStart(source.unit))
    } catch {
      discard()
      throw error
    }
  }
  private func close(interrupted: Bool) -> Audio? {
    listeners.removeAll()
    if let sleep { NSWorkspace.shared.notificationCenter.removeObserver(sleep) }
    sleep = nil
    ready = false
    input = nil
    defer { drain = nil }
    return drain?.finish(interrupted: interrupted)
  }
  /// Call before processing a host sleep event if the host also observes willSleep.
  /// NotificationCenter does not specify which observer will run first.
  public func prepareForSleep() {
    if drain != nil { partial = close(interrupted: true) }
  }
  public func finish() -> Audio? {
    defer { partial = nil }
    return partial ?? close(interrupted: false)
  }
  public func discard() {
    if let file = finish()?.file { try? FileManager.default.removeItem(at: file) }
  }
}
