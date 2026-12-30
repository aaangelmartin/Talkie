import ApplicationServices
import Contracts
import Foundation

@MainActor public final class RightCommand: Trigger {
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var emit: Sink<Gesture>?
  private var held = false
  public var pending = false
  public private(set) var eventMS = 0
  public init() {}
  public func start(_ emit: @escaping Sink<Gesture>) throws {
    stop()
    self.emit = emit
    let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
    guard
      let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: CGEventMask(mask),
        callback: { _, type, event, info in
          let owner = Unmanaged<RightCommand>.fromOpaque(info!).takeUnretainedValue()
          let code = event.getIntegerValueField(.keyboardEventKeycode)
          let flags = event.flags
          let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
          let time = Int(event.timestamp / 1_000_000)
          let consume = MainActor.assumeIsolated {
            owner.eventMS = time
            return owner.receive(type, code, flags, repeated)
          }
          return consume ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    else { throw CocoaError(.fileReadNoPermission) }
    self.tap = tap
    source = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
  }
  private func receive(_ type: CGEventType, _ code: Int64, _ flags: CGEventFlags, _ repeated: Bool)
    -> Bool
  {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      held = false
      emit?(.chord)
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    } else if type == .flagsChanged && code == 54 {
      held = flags.contains(.maskCommand) && flags.rawValue & 0x10 != 0
      if !held {
        emit?(.release)
      } else if flags.intersection([.maskShift, .maskControl, .maskAlternate]).isEmpty {
        emit?(.press)
      }
    } else if type == .keyDown && code == 53 && pending {
      if !repeated { emit?(.cancel) }
      return true
    } else if type == .keyDown && held && code == 36 && pending {
      if !repeated { emit?(.send) }
      return true
    } else if held {
      emit?(.chord)
    }
    return false
  }
  public func stop() {
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    if let tap { CFMachPortInvalidate(tap) }
    source = nil
    tap = nil
    emit = nil
    held = false
  }
}
