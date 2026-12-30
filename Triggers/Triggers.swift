import ApplicationServices
import Contracts
import Foundation

// Physical key codes and side-specific NX masks are independent of the input source.
// Coordinator owns the provisional recording, using the original event time.
package struct KeyGesture {
  private static let sides: [Int64: UInt64] = [
    54: 0x10, 55: 8, 56: 2, 60: 4, 58: 0x20, 61: 0x40, 59: 1, 62: 0x2000,
    63: CGEventFlags.maskSecondaryFn.rawValue,
  ]
  private var held = false
  package init() {}
  package mutating func receive(
    _ type: CGEventType, _ code: Int64, _ flags: CGEventFlags, repeated: Bool,
    key: Int64, pending: Bool
  ) -> Gesture? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      defer { held = false }
      return held ? .chord : nil
    }
    // ⌘ with a click is somebody else's shortcut too.
    if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) {
      defer { held = false }
      return held ? .chord : nil
    }
    if code == key, code != 53 {
      let down: Bool
      if let mask = Self.sides[key] {
        guard type == .flagsChanged else { return nil }
        down = flags.rawValue & mask != 0
      } else {
        guard type == .keyDown || type == .keyUp, !repeated else { return nil }
        down = type == .keyDown
      }
      guard down != held else { return nil }
      if down {
        let others = flags.rawValue & ~(Self.sides[key] ?? 0)
        guard others & 0x207f == 0 else { return nil }
        var modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskShift, .maskAlternate]
        switch key {
        case 54, 55: modifiers.remove(.maskCommand)
        case 56, 60: modifiers.remove(.maskShift)
        case 58, 61: modifiers.remove(.maskAlternate)
        case 59, 62: modifiers.remove(.maskControl)
        default: break
        }
        guard flags.intersection(modifiers).isEmpty else { return nil }
      }
      held = down
      return down ? .press : .release
    }
    guard type == .keyDown || type == .flagsChanged else { return nil }
    if type == .keyDown, code == 53, !repeated, pending || held {
      held = false
      return .cancel
    }
    guard held else { return nil }
    held = false
    if type == .keyDown, code == 36 || code == 76, !repeated { return .send }
    return .chord
  }
}

// The same decision controls gesture emission and suppression. A passive observer
// must never turn a Return that reached the target into a second send.
package struct KeyRouting {
  private var keys = KeyGesture()
  private var consumed = Set<Int64>()
  package private(set) var state = CommandReturnState.idle
  package init() {}
  package mutating func begin(active: Bool) {
    guard state == .idle else { return }
    state = active ? .active : .unavailable
  }
  package mutating func end() {
    state = .idle
    consumed.removeAll()
  }
  package mutating func route(
    _ type: CGEventType, _ code: Int64, _ flags: CGEventFlags, repeated: Bool = false,
    key: Int64 = 54
  ) -> (gesture: Gesture?, swallow: Bool) {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if state == .active {
        state = .unavailable
        consumed.removeAll()
      }
      // Finish a held gesture safely if its release was missed. Never discard captured
      // speech merely because the system disabled the tap.
      let held = keys.receive(type, code, flags, repeated: false, key: key, pending: false) != nil
      return (held ? .release : nil, false)
    }
    if type == .keyUp, consumed.remove(code) != nil { return (nil, true) }
    if type == .keyDown && repeated && consumed.contains(code) { return (nil, true) }
    var gesture = keys.receive(
      type, code, flags, repeated: repeated, key: key, pending: state != .idle)
    if gesture == .send {
      let other = flags.intersection([.maskShift, .maskControl, .maskAlternate])
      if state != .active || !other.isEmpty || (key == 54 && flags.rawValue & 0x18 != 0x10) {
        gesture = .chord
      }
    }
    if gesture == .cancel {
      let other = flags.intersection([.maskShift, .maskControl, .maskAlternate])
      let rightOnly = key == 54 && flags.rawValue & 0x18 == 0x10
      if !other.isEmpty || (flags.contains(.maskCommand) && !rightOnly) { gesture = .chord }
    }
    let take = state == .active && type == .keyDown && (gesture == .send || gesture == .cancel)
    if take { consumed.insert(code) }
    return (gesture, take)
  }
}

@MainActor public final class RightCommand: Trigger {
  private struct Tap {
    let port: CFMachPort
    let source: CFRunLoopSource
    func remove() {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
      CFMachPortInvalidate(port)
    }
  }
  private var passive: Tap?
  private var active: Tap?
  private var emit: Sink<Gesture>?
  private var routing = KeyRouting()
  public var onState: Sink<CommandReturnState>?
  public var pending = false {
    didSet {
      guard pending != oldValue else { return }
      if pending {
        active = install(active: true)
        routing.begin(active: active != nil)
      } else {
        active?.remove()
        active = nil
        routing.end()
      }
      onState?(routing.state)
    }
  }
  public private(set) var eventMS = 0
  public var keyCode: Int64 {
    willSet { if newValue != keyCode { reset() } }
  }
  public init(keyCode: Int64 = 54) { self.keyCode = keyCode }
  private func reset() {
    if routing.route(.tapDisabledByTimeout, 0, []).gesture != nil { emit?(.chord) }
    routing = KeyRouting()
    if pending { routing.begin(active: active != nil) }
  }
  public func start(_ emit: @escaping Sink<Gesture>) throws {
    stop()
    self.emit = emit
    passive = install(active: false)
    if passive == nil { throw CocoaError(.fileReadNoPermission) }
  }
  private func install(active: Bool) -> Tap? {
    let mask = [
      CGEventType.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown,
    ].reduce(CGEventMask(0)) {
      $0 | (1 << $1.rawValue)
    }
    let callback: CGEventTapCallBack
    if active {
      callback = { _, type, event, info in
        let owner = Unmanaged<RightCommand>.fromOpaque(info!).takeUnretainedValue()
        let swallow = MainActor.assumeIsolated { owner.receive(type, event, active: true) }
        return swallow ? nil : Unmanaged.passUnretained(event)
      }
    } else {
      callback = { _, type, event, info in
        let owner = Unmanaged<RightCommand>.fromOpaque(info!).takeUnretainedValue()
        _ = MainActor.assumeIsolated { owner.receive(type, event, active: false) }
        return Unmanaged.passUnretained(event)
      }
    }
    guard
      let port = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap,
        options: active ? .defaultTap : .listenOnly, eventsOfInterest: mask, callback: callback,
        userInfo: Unmanaged.passUnretained(self).toOpaque())
    else { return nil }
    guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
      CFMachPortInvalidate(port)
      return nil
    }
    let tap = Tap(port: port, source: source)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
    guard CGEvent.tapIsEnabled(tap: port) else {
      tap.remove()
      return nil
    }
    return tap
  }
  private func receive(_ type: CGEventType, _ event: CGEvent, active isActive: Bool) -> Bool {
    let disabled = type == .tapDisabledByTimeout || type == .tapDisabledByUserInput
    if disabled && !isActive, let passive { CGEvent.tapEnable(tap: passive.port, enable: true) }
    guard isActive == (active != nil) else { return false }
    eventMS =
      disabled ? Int(ProcessInfo.processInfo.systemUptime * 1000) : Int(event.timestamp / 1_000_000)
    let decision = routing.route(
      type, disabled ? 0 : event.getIntegerValueField(.keyboardEventKeycode),
      disabled ? [] : event.flags,
      repeated: !disabled && event.getIntegerValueField(.keyboardEventAutorepeat) != 0, key: keyCode
    )
    if disabled && isActive {
      active?.remove()
      active = nil
      onState?(.unavailable)
    }
    if let gesture = decision.gesture { emit?(gesture) }
    return decision.swallow
  }
  public func stop() {
    pending = false
    passive?.remove()
    passive = nil
    reset()
    emit = nil
  }
  isolated deinit { stop() }
}
