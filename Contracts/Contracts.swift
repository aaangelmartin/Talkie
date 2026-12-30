import Foundation

public enum API {
  public static let version = 1
  public static let service = "com.aaangelmartin.talkie.SpeechHelper"
  public static let sampleRate = 16000
}

public enum Gesture: Sendable, Equatable {
  case press, release, chord, toggle, send, cancel
  case connected(UInt64)
  case orange(epoch: UInt64, ms: Int)
  case link(epoch: UInt64, ms: Int)
}
public typealias Sink<T: Sendable> = @MainActor @Sendable (T) -> Void
@MainActor public protocol Trigger: Sendable {
  func start(_ emit: @escaping Sink<Gesture>) throws
  func stop()
}

// Raw little-endian Float32, mono, 16 kHz. Only the committed prefix is readable.
public struct Audio: Sendable, Codable, Equatable {
  public let id: UUID
  public let file: URL
  public let samples: Int
  public let incomplete: Bool
  public init(_ id: UUID, _ file: URL, _ samples: Int, incomplete: Bool = false) {
    self.id = id
    self.file = file
    self.samples = samples
    self.incomplete = incomplete
  }
}
public enum RecordingEvent: Sendable {
  case level(UUID, Float)
  case committed(Audio)
  case interrupted(UUID)
}
@MainActor public protocol Recorder: Sendable {
  func start(_ id: UUID, emit: @escaping Sink<RecordingEvent>) throws
  func finish() -> Audio?
  func discard()
}
public struct Transcript: Sendable, Codable, Equatable {
  public let plain: String
  public let biased: String?
  public init(_ plain: String, biased: String? = nil) {
    self.plain = plain
    self.biased = biased
  }
}
public enum ModelState: Sendable, Equatable { case idle, loading, ready, failed }
public protocol Speech: Sendable {
  func advance(_ audio: Audio) async throws
  func prepare() async throws
  func state() async -> ModelState
  func transcribe(_ audio: Audio, words: [String]) async throws -> Transcript
  func cancel(_ id: UUID) async
}
public struct Field: Sendable, Equatable, Hashable {
  public let pid: Int32
  public let token: UUID
  public let bundleID: String
  public init(_ pid: Int32, _ token: UUID, _ bundleID: String) {
    self.pid = pid
    self.token = token
    self.bundleID = bundleID
  }
}
public struct Context: Sendable, Equatable {
  public var selectionRange: NSRange?
  public var selection = "", nearby = "", window = "", project = [String]()
  public init() {}
}
/// `taken`: the app read the text but has no way to show it, like a terminal.
public enum Paste: Sendable { case blocked, unverified, taken, verified }
public struct Correction: Sendable, Codable, Equatable {
  public let id: UUID
  public let before, after: String
  public let undo: Bool
  public init(_ id: UUID, _ before: String, _ after: String, undo: Bool = false) {
    self.id = id
    self.before = before
    self.after = after
    self.undo = undo
  }
}
@MainActor public protocol Destination: Sendable {
  func current() -> Field?
  func observe(_ change: @escaping Sink<Void>)
  func context(_ field: Field) async -> Context
  func configure(excluded: Set<String>, electron: Set<String>)
  func replace(_ text: String, into field: Field, selection: String, range: NSRange) async -> Paste
  func paste(_ text: String, into field: Field) async -> Paste
  func deleteLast(in field: Field) -> Bool
  func pressReturn(in field: Field)
  func enter(_ field: Field)
  func corrections(_ id: UUID, in field: Field, emit: @escaping Sink<Correction>)
}
public struct Preferences: Sendable, Codable, Equatable {
  public var interfaceLanguage = InterfaceLanguage.english
  public var sounds = true, openAtLogin = false
  public var triggerDevice: String?
  public var dji = false, literal = false
  public var microphone: String?
  public var electron = Set<String>()
  public var excluded = Set<String>()
  /// Apps where sending waits for a second press.
  public var askFirst = Set<String>()
  public var snippets = [String: String](), styles = [String: String]()
  /// The first-run guide has been finished or skipped.
  public var onboarded = false
  /// Keep a small pill on screen between dictations.
  public var alwaysPill = false
  public init() {}
}
public enum Intent: Sendable, Equatable {
  case text(String)
  case deleteLast, send, newline, discard
  case rewrite(String)
}
/// One change to the text. `range` counts characters of the final text.
public struct Edit: Sendable, Equatable, Codable {
  public enum Kind: String, Sendable, Codable, CaseIterable {
    case fusion, term, symbol, filler, repetition, correction, format, list, punctuation, style
    case snippet
  }
  public package(set) var range: Range<Int>
  public package(set) var before: String
  public package(set) var kind: Kind
  public init(range: Range<Int>, before: String, kind: Kind) {
    self.range = range
    self.before = before
    self.kind = kind
  }
}

public protocol TextEngine: Sendable {
  func analyze(_ speech: Transcript, context: Context, words: [String], app: String,
    preferences: Preferences) -> (Intent, [Edit])
  func updated(with corrections: [Correction]) -> any TextEngine
  func words(_ context: Context, vocabulary: [String], app: String) -> [String]
  func interpret(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Intent
}
extension TextEngine {
  public func analyze(_ speech: Transcript, context: Context, words: [String], app: String,
    preferences: Preferences) -> (Intent, [Edit]) {
    (interpret(speech, context: context, words: words, app: app, preferences: preferences), [])
  }
  public func updated(with corrections: [Correction]) -> any TextEngine { self }
}
public struct Entry: Sendable, Codable, Equatable {
  public enum Kind: String, Codable, Sendable { case dictation, meeting }
  /// What became of the text. Nil for entries saved before this was recorded.
  public enum Outcome: String, Codable, Sendable {
    case pasted, switched, blocked, cancelled, asleep, recovered
  }
  public var outcome: Outcome?
  public let audio: Audio
  public let original: Transcript
  public let text, app: String
  public let date: Date
  public let kind: Kind
  public let edits: [Edit]
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(c.decode(Audio.self, forKey: .audio), c.decode(Transcript.self, forKey: .original),
      c.decode(String.self, forKey: .text), c.decode(String.self, forKey: .app),
      date: c.decode(Date.self, forKey: .date), kind: c.decode(Kind.self, forKey: .kind),
      edits: c.decodeIfPresent([Edit].self, forKey: .edits) ?? [],
      outcome: c.decodeIfPresent(Outcome.self, forKey: .outcome))
  }
  public init(
    _ audio: Audio, _ original: Transcript, _ text: String, _ app: String, date: Date = Date(),
    kind: Kind = .dictation, edits: [Edit] = [], outcome: Outcome? = nil
  ) {
    self.outcome = outcome
    self.audio = audio
    self.original = original
    self.text = text
    self.edits = edits
    self.app = app
    self.date = date
    self.kind = kind
  }
}
@MainActor public protocol Store: Sendable {
  func save(_ entry: Entry) throws
  func history() throws -> [Entry]
  func corrections() throws -> [Correction]
  func learn(_ correction: Correction) throws
  func vocabulary() throws -> [String]
  func terms() throws -> [Term]
  func upsert(_ term: Term) throws
  /// Forget a word: drop the saved term and outvote the corrections that taught it.
  func remove(_ word: String) throws
  /// Delete every saved dictation and return the identifiers whose audio must go too.
  func clear() throws -> [UUID]
  func preferences() throws -> Preferences
  func update(_ preferences: Preferences) throws
}
public struct Term: Codable, Sendable, Equatable {
  public enum Source: String, Codable, Sendable {
    case manual, learned, imported, project, technical
  }
  public let word: String
  public let source: Source
  public let spoken: [String]
  public init(_ word: String, source: Source, spoken: [String] = []) {
    self.word = word
    self.source = source
    self.spoken = spoken
  }
}
public protocol Rewriter: Sendable {
  func rewrite(selection: String, instruction: String) async throws -> String
}

@MainActor public protocol InputRecorder: AnyObject, Recorder {
  var microphoneUID: String? { get set }
  var ready: Bool { get }
  func prepareForSleep()
}
@MainActor public protocol RemoteTrigger: AnyObject, Trigger {
  var enabled: Bool { get set }
  var connected: Bool { get }
  var onConnection: Sink<Bool>? { get set }
}
extension Speech { public func advance(_ audio: Audio) async throws {} }
extension Destination {
  public func deleteLast(in field: Field) -> Bool { false }
  public func pressReturn(in field: Field) {}
  public func configure(excluded: Set<String>, electron: Set<String>) {}
  public func replace(_ text: String, into field: Field, selection: String, range: NSRange) async
    -> Paste
  { .blocked }
}
