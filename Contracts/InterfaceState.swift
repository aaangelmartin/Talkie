import Foundation

extension API { public static let minorVersion = 7 }
public enum InterfaceLanguage: String, Codable, CaseIterable, Sendable {
  case system
  case english = "en"
  case spanish = "es"
}
extension Preferences {
  private enum CodingKeys: String, CodingKey {
    case electron, dji, literal, microphone, excluded, askFirst, snippets, styles,
      interfaceLanguage,
      sounds, openAtLogin, triggerDevice, onboarded, alwaysPill
  }
  // Preserve v1 defaults when opening an existing installation.
  public init(from decoder: Decoder) throws {
    self.init()
    let c = try decoder.container(keyedBy: CodingKeys.self)
    dji = try c.decodeIfPresent(Bool.self, forKey: .dji) ?? dji
    literal = try c.decodeIfPresent(Bool.self, forKey: .literal) ?? literal
    microphone = try c.decodeIfPresent(String.self, forKey: .microphone)
    electron = try c.decodeIfPresent(Set<String>.self, forKey: .electron) ?? electron
    excluded = try c.decodeIfPresent(Set<String>.self, forKey: .excluded) ?? excluded
    askFirst = try c.decodeIfPresent(Set<String>.self, forKey: .askFirst) ?? askFirst
    snippets = try c.decodeIfPresent([String: String].self, forKey: .snippets) ?? snippets
    styles = try c.decodeIfPresent([String: String].self, forKey: .styles) ?? styles
    interfaceLanguage =
      try c.decodeIfPresent(InterfaceLanguage.self, forKey: .interfaceLanguage) ?? interfaceLanguage
    sounds = try c.decodeIfPresent(Bool.self, forKey: .sounds) ?? sounds
    openAtLogin = try c.decodeIfPresent(Bool.self, forKey: .openAtLogin) ?? openAtLogin
    triggerDevice = try c.decodeIfPresent(String.self, forKey: .triggerDevice)
    onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? onboarded
    alwaysPill = try c.decodeIfPresent(Bool.self, forKey: .alwaysPill) ?? alwaysPill
  }
}
public struct Device: Identifiable, Sendable, Equatable {
  public enum State: Sendable { case available, selected, active, unavailable, permissionRequired }
  public let id, name: String
  public let state: State
  public init(_ id: String, name: String, state: State) {
    self.id = id
    self.name = name
    self.state = state
  }
}
public enum DJILink: Sendable, Equatable {
  case disabled, permissionRequired, searching, connecting
  case connected(epoch: UInt64)
  /// The mic is there but another app holds its buttons, which take one app at a time.
  case busy
  case disconnected, failed
}
public enum ModelProgress: Sendable, Equatable {
  case missing
  case downloading(received: Int64, total: Int64?)
  case verifying, preparing, ready, failed
}
public enum Permission: String, CaseIterable, Sendable { case microphone, accessibility, bluetooth }
public enum Grant: Sendable { case unasked, denied, allowed }
public enum CommandReturnState: Sendable { case idle, active, unavailable }
public struct InterfaceState: Sendable, Equatable {
  public var languageLimited = false
  public var commandReturn = CommandReturnState.idle
  public var microphones = [Device](), triggers = [Device]()
  public var link = DJILink.disabled
  public var model = ModelProgress.missing
  public var grants = [Permission: Grant]()
  public init() {}
}
@MainActor public protocol InterfaceStatus: Sendable {
  // Emit the initial value immediately and subsequent changes until cancelled.
  func observe(_ update: @escaping Sink<InterfaceState>) -> @MainActor @Sendable () -> Void
}
