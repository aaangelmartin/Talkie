import Contracts
import Foundation

@MainActor public final class Controls: Trigger {
  private var emit: Sink<Gesture>?
  public init() {}
  public func start(_ emit: @escaping Sink<Gesture>) { self.emit = emit }
  public func fire(_ gesture: Gesture) { emit?(gesture) }
  public func stop() { emit = nil }
}
@MainActor public final class Microphone: Recorder {
  private var audio: Audio?
  public init() {}
  public func start(_ id: UUID, emit: @escaping Sink<RecordingEvent>) throws {
    guard audio == nil else { throw CocoaError(.fileWriteFileExists) }
    let clip = Audio(id, URL(fileURLWithPath: "/virtual/clip.pcm"), 16000)
    audio = clip
    emit(.level(id, 0.5))
    emit(.committed(clip))
  }
  public func finish() -> Audio? {
    defer { audio = nil }
    return audio
  }
  public func discard() { audio = nil }
}
public actor Voice: Speech {
  private var status = ModelState.idle
  private var cancelled = Set<UUID>()
  public init() {}
  public func prepare() { status = .ready }
  public func state() -> ModelState { status }
  public func transcribe(_ audio: Audio, words: [String]) throws -> Transcript {
    if cancelled.contains(audio.id) { throw CancellationError() }
    return Transcript("plain", biased: words.first)
  }
  public func cancel(_ id: UUID) { cancelled.insert(id) }
}
@MainActor public final class Editor: Destination {
  public var field: Field? { didSet { change?(()) } }
  public private(set) var text = ""
  public var correction: Sink<Correction>?
  private var change: Sink<Void>?
  public init() {}
  public func current() -> Field? { field }
  public func observe(_ change: @escaping Sink<Void>) { self.change = change }
  public func context(_ field: Field) async -> Context {
    var c = Context()
    if field == self.field { c.nearby = text }
    return c
  }
  public func paste(_ text: String, into field: Field) -> Paste {
    guard field == self.field && !text.isEmpty else { return .blocked }
    self.text += text
    return .verified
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
  private var entries = [Entry](), prefs = Preferences(), votes = [UUID: Correction]()
  public init() {}
  public func save(_ entry: Entry) {
    entries.removeAll { $0.audio.id == entry.audio.id }
    entries.insert(entry, at: 0)
  }
  public func history() -> [Entry] { entries }
  public func learn(_ correction: Correction) { votes[correction.id] = correction }
  public func vocabulary() -> [String] {
    Dictionary(grouping: votes.values, by: { $0.after }).filter {
      $0.value.count >= 2 && !$0.value.contains(where: \.undo)
    }.keys.sorted()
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
