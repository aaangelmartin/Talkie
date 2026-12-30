import Contracts
import Core
import Foundation

@MainActor public final class DictationSession {
  private let preferences: Preferences
  private let recorder: any InputRecorder
  private let speech: any Speech
  private let target: any Destination
  private var engine: any TextEngine
  private let store: any Store
  private var coordinator: Coordinator
  private var work = [UUID: Task<Void, Never>]()
  private var pastes = [UUID: Task<Void, Never>]()
  private var apps = [UUID: String]()
  private var contexts = [UUID: Task<Context, Never>]()
  private var prefixes = [UUID: Task<Void, Never>]()
  private var advanced = [UUID: Int]()
  private var sounded: UUID?
  public func replaceEngine(_ next: any TextEngine) { engine = next }
  public var pending: Sink<Bool> = { _ in }
  public var status: Sink<String> = { _ in }
  public var progress: Sink<ModelProgress> = { _ in }
  public var cue: @MainActor () -> Void = {}
  public var active: Set<UUID> {
    var ids = Set(work.keys)
    if let id = coordinator.capture?.id { ids.insert(id) }
    return ids
  }
  public init(
    _ preferences: Preferences, recorder: any InputRecorder, speech: any Speech,
    target: any Destination, engine: any TextEngine, store: any Store
  ) {
    self.preferences = preferences
    self.recorder = recorder
    self.speech = speech
    self.target = target
    self.engine = engine
    self.store = store
    coordinator = Coordinator(preferences)
    recorder.microphoneUID = preferences.microphone
    target.configure(excluded: preferences.excluded, electron: preferences.electron)
    target.observe { [weak self] _ in self?.process(.lostFocus) }
  }
  private func clear(_ id: UUID) {
    apps[id] = nil
    contexts.removeValue(forKey: id)?.cancel()
    prefixes.removeValue(forKey: id)?.cancel()
    advanced[id] = nil
  }
  private func receive(_ event: RecordingEvent) {
    switch event {
    case .level(let id, let value):
      if coordinator.capture?.id == id && preferences.sounds && recorder.ready && value > 0
        && sounded != id
      {
        sounded = id
        cue()
      }
    case .committed(let audio):
      let id = audio.id
      guard coordinator.capture?.id == id, audio.samples > 15 * API.sampleRate,
        audio.samples - (advanced[id] ?? 0) >= 5 * API.sampleRate
      else { return }
      advanced[id] = audio.samples
      let previous = prefixes[id]
      prefixes[id] = Task { [speech] in
        await previous?.value
        guard !Task.isCancelled, self.advanced[id] != nil else { return }
        try? await speech.advance(audio)
      }
    case .interrupted(let id): process(.interrupted(id))
    }
  }
  public func process(_ event: Event, at time: Int? = nil) {
    if case .sleep = event { recorder.prepareForSleep() }
    let field: Field?
    switch event {
    case .lostFocus, .sleep: field = nil
    default: field = target.current()
    }
    let wasWaiting = coordinator.awaitingLink
    let effects = coordinator.handle(
      event, at: time ?? Int(ProcessInfo.processInfo.systemUptime * 1000), field: field)
    if wasWaiting && !coordinator.awaitingLink { status("ready") }
    pending(coordinator.capture != nil || !coordinator.queue.isEmpty)
    for effect in effects {
      switch effect {
      case .open(let id):
        apps[id] = field?.bundleID
        do {
          try recorder.start(id) { [weak self] event in
            self?.receive(event)
          }
          if let field {
            contexts[id] = Task { await target.context(field) }
          }
          status("recording")
          process(.opened(id))
          Task {
            progress(.preparing)
            do {
              try await speech.prepare()
              progress(.ready)
            } catch { progress(.failed) }
          }
          DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
            if self?.coordinator.capture?.id == id { self?.process(.tick) }
          }
        } catch {
          apps[id] = nil
          process(.closed(id, nil))
          status("error")
        }
      case .close(let id):
        status("ready")
        let audio = recorder.finish()
        process(.closed(id, audio))
        if audio?.samples ?? 0 == 0 {
          clear(id)
          status("error")
        }
      case .discard(let id):
        recorder.discard()
        clear(id)
        Task { await speech.cancel(id) }
        status("ready")
      case .cancel(let id):
        clear(id)
        work.removeValue(forKey: id)?.cancel()
        pastes.removeValue(forKey: id)?.cancel()
        Task { await speech.cancel(id) }
      case .recognize(let audio):
        recognize(audio, app: apps.removeValue(forKey: audio.id) ?? "")
      case .deliver(let id, let field, let text):
        pastes[id] = Task {
          defer { pastes[id] = nil }
          guard !Task.isCancelled else { return }
          guard coordinator.queue.first?.field == field else {
            process(.pasted(id, .blocked))
            return
          }
          let result = await target.paste(text, into: field)
          if !Task.isCancelled {
            if result == .verified {
              target.corrections(id, in: field) { [weak self] change in
                guard let self else { return }
                do {
                  try store.learn(change)
                  engine = engine.updated(with: try store.corrections())
                } catch { status("error") }
              }
            }
            process(.pasted(id, result))
          }
        }
      case .pressReturn(let field): target.pressReturn(in: field)
      case .enter(let id, let field):
        if id != nil && preferences.autoSend.contains(field.bundleID) { target.enter(field) }
      case .savedOnly: status("saved")
      case .confirm: status("confirm")
      }
    }
    if coordinator.capture != nil { status("recording") }
  }
  private func recognize(_ audio: Audio, app: String) {
    let id = audio.id
    work[id] = Task {
      let slow = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        guard let self, self.coordinator.capture == nil else { return }
        self.status("waiting")
      }
      defer {
        slow.cancel()
        work[id] = nil
        clear(id)
      }
      do {
        let context = await contexts[id]?.value ?? Context()
        let vocabulary = try store.vocabulary()
        let selected = engine.words(context, vocabulary: vocabulary, app: app)
        let words = Array(selected.prefix(30))
        await prefixes[id]?.value
        try Task.checkCancellation()
        let speechResult: Transcript
        do {
          speechResult = try await speech.transcribe(audio, words: words)
        } catch {
          try Task.checkCancellation()
          slow.cancel()
          progress(.preparing)
          if coordinator.capture == nil { status("retry") }
          speechResult = try await speech.transcribe(audio, words: words)
        }
        try Task.checkCancellation()
        progress(.ready)
        if coordinator.capture == nil { status("ready") }
        let (intent, edits) = engine.analyze(
          speechResult, context: context, words: words, app: app, preferences: preferences)
        guard case .text(let text) = intent else {
          try store.save(Entry(audio, speechResult, speechResult.plain, app))
          status("saved")
          process(.recognized(id, nil))
          return
        }
        try store.save(Entry(audio, speechResult, text, app, edits: edits))
        process(.recognized(id, text))
      } catch {
        if !Task.isCancelled {
          status("error")
          process(.recognized(id, nil))
        }
      }
    }
  }
}
