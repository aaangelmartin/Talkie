import ApplicationServices
import Contracts
import Foundation

// Physical key codes and side-specific NX masks are independent of the input source.
// Coordinator owns tapMS and the provisional recording, using the original event time.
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
        case 54,55: modifiers.remove(.maskCommand)
        case 56,60: modifiers.remove(.maskShift)
        case 58,61: modifiers.remove(.maskAlternate)
        case 59,62: modifiers.remove(.maskControl)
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
    if type == .keyDown, (code == 36 || code == 76), !repeated { return .send }
    return .chord
  }
}

@MainActor public final class RightCommand: Trigger {
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var emit: Sink<Gesture>?
  private var keys = KeyGesture()
  public var pending = false
  public private(set) var eventMS = 0
  public var keyCode: Int64 {
    willSet { if newValue != keyCode { reset() } }
  }
  public init(keyCode: Int64 = 54) { self.keyCode = keyCode }
  private func reset() {
    if let gesture = keys.receive(.tapDisabledByTimeout, 0, [], repeated: false,
                                  key: keyCode, pending: pending) { emit?(gesture) }
  }
  public func start(_ emit: @escaping Sink<Gesture>) throws {
    stop()
    self.emit = emit
    let mask = [CGEventType.flagsChanged, .keyDown, .keyUp].reduce(CGEventMask(0)) {
      $0 | (1 << $1.rawValue)
    }
    guard let tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
      eventsOfInterest: mask, callback: { _, type, event, info in
        let owner = Unmanaged<RightCommand>.fromOpaque(info!).takeUnretainedValue()
        MainActor.assumeIsolated {
          if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            owner.reset()
            if let tap = owner.tap { CGEvent.tapEnable(tap: tap, enable: true) }
          } else {
            owner.eventMS = Int(event.timestamp / 1_000_000)
            if let gesture = owner.keys.receive(
              type, event.getIntegerValueField(.keyboardEventKeycode), event.flags,
              repeated: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
              key: owner.keyCode, pending: owner.pending
            ) { owner.emit?(gesture) }
          }
        }
        return Unmanaged.passUnretained(event)
      }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    else { throw CocoaError(.fileReadNoPermission) }
    self.tap = tap
    source = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
  }
  public func stop() {
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    if let tap { CFMachPortInvalidate(tap) }
    source = nil
    tap = nil
    reset()
    emit = nil
  }
  isolated deinit { stop() }
}
