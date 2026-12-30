import Foundation
import Observation

/// The five cues are the walkie itself: contacts closing and radio static. No notes.
public enum Tone: CaseIterable, Sendable {
  /// `press` answers the key at once. `start` comes when the microphone really hears.
  case press, start, done, sent, cancel, error
  enum Part {
    /// A key or relay: a short dull knock and the contact on top. Pitch 1 is the talk key.
    case click(at: Double, pitch: Double, gain: Double)
    /// Static through a radio band whose centre moves between two frequencies.
    case hiss(at: Double, length: Double, from: Double, to: Double, gain: Double)
  }
  var parts: [Part] {
    switch self {
    case .press: [.click(at: 0, pitch: 1, gain: 1), .click(at: 0.019, pitch: 1.7, gain: 0.55)]
    case .start:
      [.hiss(at: 0, length: 0.05, from: 1500, to: 1500, gain: 0.5), .click(at: 0.05, pitch: 1.7, gain: 0.6)]
    case .done:
      [.hiss(at: 0, length: 0.07, from: 1500, to: 1100, gain: 0.45),
        .click(at: 0.066, pitch: 1.25, gain: 0.8)]
    case .sent:
      [.click(at: 0, pitch: 1, gain: 0.8), .hiss(at: 0.02, length: 0.13, from: 500, to: 2600, gain: 0.5),
        .click(at: 0.15, pitch: 1.6, gain: 1)]
    case .cancel:
      [.click(at: 0, pitch: 1, gain: 0.8), .click(at: 0.085, pitch: 0.62, gain: 0.9)]
    case .error:
      [.click(at: 0, pitch: 0.55, gain: 1), .click(at: 0.14, pitch: 0.55, gain: 1)]
    }
  }
  /// 48 kHz mono, always the same samples. Under 0.3 s.
  public func samples() -> [Int16] {
    let rate = 48000.0
    var mix = [Double](repeating: 0, count: Int(0.29 * rate))
    var seed: UInt32 = 7
    func noise() -> Double {
      seed = seed &* 1_664_525 &+ 1_013_904_223
      return Double(seed >> 8) / Double(1 << 23) - 1
    }
    for part in parts {
      // State-variable band pass: cheap, and its centre can move.
      var low = 0.0, band = 0.0
      func pass(_ input: Double, _ centre: Double, _ width: Double) -> Double {
        let f = 2 * sin(Double.pi * min(centre, 7000) / rate)
        low += f * band
        band += f * (input - low - width * band)
        return band * width
      }
      switch part {
      case .click(let at, let pitch, let gain):
        let start = Int(at * rate)
        for i in 0..<Int(0.06 * rate) where start + i < mix.count {
          let t = Double(i) / rate, rise = min(1, t / 0.0004)
          let contact = pass(noise(), 2100 * pitch, 0.9) * exp(-t * 150)
          let knock = sin(2 * .pi * 165 * pitch * t) * exp(-t * 75)
          mix[start + i] += gain * rise * (1.5 * contact + 0.5 * knock)
        }
      case .hiss(let at, let length, let from, let to, let gain):
        let start = Int(at * rate), count = Int(length * rate)
        for i in 0..<count where start + i < mix.count {
          let x = Double(i) / Double(count), edge = min(1, Double(min(i, count - i)) / 190)
          mix[start + i] += gain * edge * pass(noise(), from * pow(to / from, x), 0.7)
        }
      }
    }
    let end = (mix.lastIndex { abs($0) > 0.002 } ?? 0) + 1
    let peak = mix.reduce(0) { max($0, abs($1)) }
    return mix[..<end].enumerated().map { i, value in
      let edge = min(1, Double(min(i, end - 1 - i)) / 48)
      return Int16(6500 * edge * value / max(peak, 0.001))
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
  /// Throw away what is being dictated or transcribed.
  case cancel
  case alwaysPill(Bool)
  case microphone(String?), dji(Bool), literal(Bool), test(Bool), practice(Bool), onboarded
  case allow(Permission)
  case add(Term), forget(String)
  /// A nil text removes the snippet.
  case snippet(String, String?)
  case style(app: String, String), exclude(app: String, Bool), askFirst(app: String, Bool)
  case forgetApp(String)
  case copyEntry(UUID), revert(UUID, edit: Int), clearHistory
  case recover(UUID), discardRecovered(UUID)
}
/// What the guide teaches, one key at a time.
public enum Lesson: String, CaseIterable, Sendable { case talk, send, cancel }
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
  /// The real talk key is down.
  public var held = false
  public var testing = false
  /// The first-run guide is waiting for a dictation, which stays inside the guide.
  public var practising = false
  public var practice: String?
  /// The moves the user has already made in the guide.
  public var tried = Set<Lesson>()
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
