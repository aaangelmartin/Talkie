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
}
@MainActor @Observable public final class Workspace {
  public var devices = InterfaceState()
  public var preferences = Preferences()
  public var status = "ready"
  public var level: Float = 0
  public var queued = 0
  public var capture = CapturePhase.idle
  public var delivery = DeliveryPhase.idle
  public var interrupted = false
  public var recovered = [Audio]()
  public var proposal: Proposal?
  public var loginApproval = false
  public var history = [Entry]()
  @ObservationIgnored public var perform: Sink<Action> = { _ in }
  public init() {}
}
