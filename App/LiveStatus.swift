import Capture
import Contracts
import Foundation

@MainActor final class LiveStatus: InterfaceStatus {
  private let monitor = MicrophoneMonitor()
  private var observers = [UUID: Sink<InterfaceState>]()
  private var value = InterfaceState() {
    didSet { if oldValue != value { for update in observers.values { update(value) } } }
  }
  func observe(_ update: @escaping Sink<InterfaceState>) -> @MainActor @Sendable () -> Void {
    let token = UUID()
    observers[token] = update
    update(value)
    return { [weak self] in self?.observers[token] = nil }
  }
  func start(_ preferences: Preferences) {
    value.triggers = [Device("keyboard", name: "⌘", state: .selected)]
    if preferences.dji {
      value.triggers.append(Device("dji", name: "DJI Mic 3", state: .selected))
      if case .connected = value.link {} else { value.link = .searching }
    }
    try? monitor.observe { [weak self] inputs in
      self?.value.microphones = inputs.map { input in
        let selected = preferences.microphone.map { $0 == input.uid } ?? input.isDefault
        return Device(input.uid, name: input.name, state: selected ? .selected : .available)
      }
    }
  }
  func languageLimited(_ limited: Bool) { value.languageLimited = limited }
  func commandReturn(_ state: CommandReturnState) { value.commandReturn = state }
  func grants(_ grants: [Permission: Grant]) { value.grants = grants }
  func link(_ state: DJILink) { value.link = state }
  func model(_ state: ModelProgress) { value.model = state }
}
