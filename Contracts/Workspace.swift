import Foundation
import Observation

public enum Tone: CaseIterable, Sendable {
  case start, done, sent, cancel, error
  public var notes: [Double] {
    switch self {
    case .start: [740]
    case .done: [880,660]
    case .sent: [880,990,1320]
    case .cancel: [440,330]
    case .error: [220,220]
    }
  }
  public func samples() -> [Int16] {
    notes.flatMap { hz in
      (0..<3840).map { i in
        let envelope = min(1.0, Double(min(i,3839-i))/480)
        return Int16(3500 * envelope * sin(2 * Double.pi * hz * Double(i)/48000))
      }
    }
  }
}
public struct Proposal: Equatable, Sendable {
  public let original, replacement: String
  public var copyOnly: Bool
  public init(_ original: String, _ replacement: String, copyOnly: Bool = false) {
    self.original = original
    self.replacement = replacement
    self.copyOnly = copyOnly
  }
}
public enum CapturePhase: Sendable { case idle, opening, recording, closing }
public enum DeliveryPhase: Sendable { case idle, transcribing, pasting }
public enum Action: Sendable {
  case talk, accept, discard, copy, download, pause, reloadLists
  case sounds(Bool), login(Bool), language(InterfaceLanguage)
  // v1.6. Everything saves at once.
  /// Answer "Tap again to send" from the pill.
  case send
  case dismissNotice
  case microphone(String?), dji(Bool), literal(Bool), test(Bool), practice(Bool), onboarded
  case allow(Permission)
  case add(Term), forget(String)
  /// A nil text removes the snippet.
  case snippet(String, String?)
  case style(app: String, String), exclude(app: String, Bool), autoSend(app: String, Bool)
  case forgetApp(String)
  case copyEntry(UUID), revert(UUID, edit: Int), clearHistory
  case recover(UUID), discardRecovered(UUID)
}
/// Something that just happened and the pill has to say.
public enum Notice: String, CaseIterable, Sendable {
  case pasted, sent, confirm, saved, cancelled, silence, disconnected
  case deleted, undeletable, microphone, untranscribed
  /// There is nowhere to type, or no voice model yet.
  case field, model
  /// A setting could not be written to disk.
  case unsaved
  case rewriteUnavailable, rewriteTimeout, rewriteLength
}
@MainActor @Observable public final class Workspace {
  public var devices = InterfaceState()
  public var preferences = Preferences()
  public var status = "ready"
  public var level: Float = 0 {
    didSet { levels = Array(levels.dropFirst()) + [Self.height(level)] }
  }
  /// The last eighteen levels as bar heights, newest at the end.
  public var levels = Workspace.flat
  public static let flat = [Float](repeating: 0, count: 18)
  public var queued = 0
  public var capture = CapturePhase.idle {
    didSet {
      guard (capture == .idle) != (oldValue == .idle) else { return }
      started = capture == .idle ? nil : Date()
      levels = Self.flat
    }
  }
  public var delivery = DeliveryPhase.idle
  public var interrupted = false
  public var recovered = [Audio]()
  public var proposal: Proposal?
  public var loginApproval = false
  public var history = [Entry]()
  public var notice: Notice?
  /// When the current recording began, for the time on the screen.
  public var started: Date?
  /// The recording goes on without the key held.
  public var handsFree = false
  /// The real talk key is down.
  public var held = false
  public var testing = false
  /// The first-run guide is waiting for a dictation, which stays inside the guide.
  public var practising = false
  public var practice: String?
  public var recovering: UUID?
  public var terms = [Term]()
  /// When each learned word was last corrected, if that dictation is still in history.
  public var learned = [String: Date]()
  /// Display names of the apps in history and preferences, by bundle identifier.
  public var apps = [String: String]()
  public var isDelivering: Bool { delivery != .idle || queued > 0 }
  @ObservationIgnored public var perform: Sink<Action> = { _ in }
  public init() {}

  /// Speech peaks span about 46 dB. A linear bar would barely move with a normal voice.
  nonisolated static func height(_ peak: Float) -> Float {
    peak > 0 ? min(1, max(0, (20 * log10(peak) + 46) / 40)) : 0
  }
}
