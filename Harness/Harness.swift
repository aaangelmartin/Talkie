import Language
import Contracts
import Foundation

@MainActor public final class Controls: RemoteTrigger {
  public var enabled = false
  public var connected = false { didSet { onConnection?(connected) } }
  public var onConnection: Sink<Bool>?
  private var emit: Sink<Gesture>?
  public init() {}
  public func start(_ emit: @escaping Sink<Gesture>) { self.emit = emit }
  public func fire(_ gesture: Gesture) { emit?(gesture) }
  public func stop() { emit = nil }
}
@MainActor public final class Microphone: InputRecorder {
  public var microphoneUID: String?
  public var ready = false
  public var file = URL(fileURLWithPath: "/virtual/clip.pcm")
  public var samples = 16000
  public func prepareForSleep() {
    if let a = audio { audio = Audio(a.id, a.file, a.samples, incomplete: true) }
    ready = false
  }
  private var audio: Audio?
  public init() {}
  public func start(_ id: UUID, emit: @escaping Sink<RecordingEvent>) throws {
    guard audio == nil else { throw CocoaError(.fileWriteFileExists) }
    let clip = Audio(id, file, samples)
    audio = clip
    ready = true
    emit(.level(id, 0.5))
    emit(.committed(clip))
  }
  public func finish() -> Audio? {
    defer {
      audio = nil
      ready = false
    }
    return audio
  }
  public func discard() {
    audio = nil
    ready = false
  }
}
public actor Voice: Speech {
  private var status = ModelState.idle
  public private(set) var prefixes = [Audio]()
  public private(set) var attempts = [Audio]()
  public var phrase = "plain"
  public func say(_ text: String) { phrase = text }
  private var fail = false
  public func crashNext() { fail = true }
  public func advance(_ audio: Audio) { prefixes.append(audio) }
  private var cancelled = Set<UUID>()
  public init() {}
  public func prepare() { status = .ready }
  public func state() -> ModelState { status }
  public func transcribe(_ audio: Audio, words: [String]) throws -> Transcript {
    attempts.append(audio)
    if fail {
      fail = false
      throw CocoaError(.xpcConnectionInterrupted)
    }
    if cancelled.contains(audio.id) { throw CancellationError() }
    return Transcript(phrase, biased: words.first)
  }
  public func cancel(_ id: UUID) { cancelled.insert(id) }
}
@MainActor public final class Editor: Destination {
  private var last: (Field, String, String)?
  public func deleteLast(in field: Field) -> Bool {
    guard let last, last.0 == field, current() == field, last.1 == text else { return false }
    text = last.2
    self.last = nil
    return true
  }
  public var field: Field? { didSet { last = nil; change?(()) } }
  public private(set) var text = ""
  public var pasteResult = Paste.verified
  public var willPaste: (() -> Void)?
  public var selectionRange: NSRange?
  public var excluded = Set<String>(), electron = Set<String>()
  public func configure(excluded: Set<String>, electron: Set<String>) {
    self.excluded = excluded
    self.electron = electron
  }
  public func replace(_ replacement: String, into field: Field, selection: String, range: NSRange)
    async -> Paste
  {
    guard field == current(), range == selectionRange, let r = Range(range, in: text),
      text[r].utf16.elementsEqual(selection.utf16)
    else { return .blocked }
    last = nil
    text.replaceSubrange(r, with: replacement)
    return .verified
  }
  public var correction: Sink<Correction>?
  private var change: Sink<Void>?
  public init() {}
  public func current() -> Field? {
    guard let field, !excluded.contains(field.bundleID) else { return nil }
    return field
  }
  public func observe(_ change: @escaping Sink<Void>) { self.change = change }
  public func context(_ field: Field) async -> Context {
    var c = Context()
    if field == current() {
      c.nearby = text
      if let selectionRange, let range = Range(selectionRange, in: text) {
        c.selectionRange = selectionRange
        c.selection = String(text[range])
      }
    }
    return c
  }
  public func paste(_ text: String, into field: Field) -> Paste {
    guard field == current() && !text.isEmpty else { return .blocked }
    willPaste?()
    last = pasteResult == .verified ? (field, self.text + text, self.text) : nil
    self.text += text
    return pasteResult
  }
  public private(set) var physicalReturns = 0
  public func pressReturn(in field: Field) {
    if field == current() {
      physicalReturns += 1
      text += "\n"
    }
  }
  public func enter(_ field: Field) { if field == self.field { text += "\n" } }
  public func corrections(_ id: UUID, in field: Field, emit: @escaping Sink<Correction>) {
    correction = emit
  }
}
public struct Words: TextEngine {
  public init() {}
  public func words(_ context: Context, vocabulary: [String], app: String) -> [String] {
    Array(vocabulary.prefix(30))
  }
  public func interpret(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Intent { .text(speech.plain) }
}
@MainActor public final class Memory: Store {
  private var entries = [Entry](), prefs = Preferences(), votes = [Correction]()
  private var saved = [String: Term]()
  public init() {}
  public func save(_ entry: Entry) {
    entries.removeAll { $0.audio.id == entry.audio.id }
    entries.insert(entry, at: 0)
  }
  public func history() -> [Entry] { entries }
  public func learn(_ correction: Correction) { votes.append(correction) }
  public func corrections() -> [Correction] { votes }
  public func vocabulary() -> [String] { terms().map(\.word) }
  public func terms() -> [Term] {
    let policy = Learned(votes)
    let learned = policy.words.filter { saved[$0] == nil }.map { word in
      Term(word, source: .learned, spoken: policy.rules.filter { $0.text == word }.map {
        $0.heard.joined(separator: " ")
      })
    }
    return (saved.values + learned).sorted { $0.word < $1.word }
  }
  public func upsert(_ term: Term) { saved[term.word] = term }
  public func remove(_ word: String) {
    saved[word] = nil
    votes += Learned.forgetting(word, in: votes)
  }
  public func clear() -> [UUID] {
    defer { entries = [] }
    return entries.map(\.audio.id)
  }
  public func preferences() -> Preferences { prefs }
  public func update(_ preferences: Preferences) { prefs = preferences }
}
public struct Echo: Rewriter {
  public init() {}
  public func rewrite(selection: String, instruction: String) async throws -> String {
    selection + instruction
  }
}

@MainActor public final class Status: InterfaceStatus {
  public init() {}
  public var state = InterfaceState() { didSet { for sink in sinks.values { sink(state) } } }
  private var sinks = [UUID: Sink<InterfaceState>]()
  public func observe(_ update: @escaping Sink<InterfaceState>) -> @MainActor @Sendable () -> Void {
    let id = UUID()
    sinks[id] = update
    update(state)
    return { [weak self] in self?.sinks[id] = nil }
  }
}
