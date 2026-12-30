import Contracts
import Core
import Rewrite
import Foundation

@MainActor public final class DictationSession {
  private var preferences: Preferences
  private let rewriter: any Rewriter
  private let clock: @MainActor () -> Int
  private var commands = [UUID: (Intent, Context, Int)]()
  private var pendingEdit: (UUID, Field, Context, String)?
  public var proposal: Sink<Proposal?> = { _ in }
  public var sound: Sink<Tone> = { _ in }
  public var level: Sink<Float> = { _ in }
  public var phases: @MainActor (CapturePhase, DeliveryPhase, Bool) -> Void = { _,_,_ in }
  public var queued: Sink<Int> = { _ in }
  public var saved: Sink<Entry> = { _ in }
  public func sounds(_ enabled: Bool) { preferences.sounds = enabled }
  private func play(_ tone: Tone) { if preferences.sounds { sound(tone) } }
  private func report(_ key: String) {
    status(key)
    if key == "error" { play(.error) }
  }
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
  private var sounded: UUID?, clicked: UUID?
  /// Dictated text on its way, so it can be handed over if it finds no field.
  private var texts = [UUID: String]()
  /// Text that could not be typed anywhere.
  public var unpasted: Sink<String> = { _ in }
  public func replaceEngine(_ next: any TextEngine) { engine = next }
  public var pending: Sink<Bool> = { _ in }
  /// What starts a dictation controls it. The pill and its buttons always work.
  public func accepts(keyboard gesture: Gesture) -> Bool {
    guard coordinator.isRemote else { return true }
    if coordinator.capture != nil { return false }
    return gesture != .cancel && gesture != .send
  }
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
    target: any Destination, engine: any TextEngine, store: any Store, rewriter: any Rewriter = LocalRewrite(),
    clock: @escaping @MainActor () -> Int = { Int(ProcessInfo.processInfo.systemUptime * 1000) }
  ) {
    self.preferences = preferences
    self.recorder = recorder
    self.speech = speech
    self.target = target
    self.engine = engine
    self.store = store
    self.rewriter = rewriter
    self.clock = clock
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
      if coordinator.capture?.id == id { level(value) }
      if coordinator.capture?.id == id && preferences.sounds && recorder.ready && value > 0
        && sounded != id && coordinator.isConfirmed
      {
        sounded = id
        cue()
        play(.start)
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
    let now = time ?? clock()
    if let edit = pendingEdit {
      switch event {
      case .gesture(.cancel), .sleep:
        if case .sleep = event { _ = coordinator.handle(.sleep, at: now, field: nil) }
        pendingEdit = nil
        proposal(nil)
        play(.cancel)
        status("ready")
        process(.commandFinished(edit.0))
        if case .gesture = event { return }
      case .gesture(let gesture):
        if coordinator.acceptsProposal(gesture, at: now) {
          pendingEdit = nil
          proposal(nil)
          apply(edit)
          return
        }
        switch gesture {
        case .connected: break
        default: return
        }
      default: break
      }
    }
    if case .sleep = event { recorder.prepareForSleep() }
    let field: Field?
    switch event {
    case .lostFocus, .sleep: field = nil
    default: field = target.current()
    }
    let wasWaiting = coordinator.awaitingLink
    let effects = coordinator.handle(
      event, at: now, field: field)
    // The click answers the finger. Opening a Bluetooth microphone takes a quarter of a second more.
    if let id = coordinator.capture?.id, clicked != id, coordinator.isConfirmed {
      clicked = id
      play(.press)
    }
    if wasWaiting && !coordinator.awaitingLink { status("ready") }
    let capture: CapturePhase = switch coordinator.phase {
    case .opening: .opening
    case .recording: .recording
    case .closing: .closing
    case nil: .idle
    }
    phases(capture, coordinator.queue.first.map { $0.pasting ? .pasting : .transcribing } ?? .idle,
      coordinator.queue.contains { $0.incomplete })
    queued(coordinator.queue.count)
    // The keyboard only watches Esc and Return for the dictations it started.
    pending((coordinator.capture != nil || !coordinator.queue.isEmpty) && !coordinator.isRemote)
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
          report("error")
        }
      case .close(let id):
        if let app = coordinator.capture?.field?.bundleID { apps[id] = app }
        status("ready")
        let audio = recorder.finish()
        process(.closed(id, audio))
        if audio?.samples ?? 0 == 0 {
          clear(id)
          report("error")
        }
      case .discard(let id):
        play(.cancel)
        recorder.discard()
        clear(id)
        Task { await speech.cancel(id) }
        status("ready")
      case .cancel(let id):
        (commands[id], texts[id]) = (nil, nil)
        status("ready")
        play(.cancel)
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
            commands[id] = nil
            process(.pasted(id, .blocked))
            return
          }
          if let (intent, context, recognizedAt) = commands.removeValue(forKey: id) {
            await command(intent, context, id, field, recognizedAt)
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
                } catch { report("error") }
              }
            }
            let sending = coordinator.queue.first?.send == true && !preferences.askFirst.contains(field.bundleID)
            if result != .blocked && !((result == .verified || result == .taken) && sending) { play(.done) }
            if result != .blocked { texts[id] = nil }
            process(.pasted(id, result))
          }
        }
      case .pressReturn(let field): target.pressReturn(in: field); play(.sent)
      case .enter(let id, let field):
        if id != nil && !preferences.askFirst.contains(field.bundleID) { target.enter(field); play(.sent) }
      case .savedOnly(let id):
        commands[id] = nil
        if let text = texts.removeValue(forKey: id) { unpasted(text) }
        status("saved")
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
        let entry: Entry
        if case .text(let text) = intent {
          entry = Entry(audio, speechResult, text, app, edits: edits)
        } else {
          entry = Entry(audio, speechResult, speechResult.plain, app)
        }
        try store.save(entry)
        saved(entry)
        if case .text = intent {
          texts[id] = entry.text
          process(.recognized(id, entry.text))
        } else if audio.incomplete {
          status("saved")
          process(.recognized(id, nil))
        } else {
          // Keep the command in delivery order, without pasting the spoken instruction.
          commands[id] = (intent, context, clock())
          process(.recognized(id, entry.original.plain))
        }
      } catch {
        if !Task.isCancelled {
          report("error")
          process(.recognized(id, nil))
        }
      }
    }
  }
}

extension DictationSession {
  private func command(_ intent: Intent, _ context: Context, _ id: UUID, _ field: Field, _ recognizedAt: Int) async {
    guard !Task.isCancelled, target.current() == field, coordinator.queue.first?.field == field,
      coordinator.queue.first?.incomplete == false else {
      process(.commandFinished(id))
      return
    }
    switch intent {
    case .deleteLast:
      if target.deleteLast(in: field) { status("deleted"); play(.done) }
      else { status("deleteUnavailable"); play(.error) }
    case .send:
      process(.spokenSend(id, recognizedAt: recognizedAt))
      return
    case .newline:
      let result = await target.paste("\n", into: field)
      guard !Task.isCancelled else { return }
      if result == .blocked { report("error") } else { play(.done) }
    case .rewrite(let instruction):
      status("rewriting")
      do {
        guard context.selectionRange != nil else { throw RewriteError.empty }
        let text = try await rewriter.rewrite(selection: context.selection, instruction: instruction)
        try Task.checkCancellation()
        if coordinator.queue.first?.field == field && coordinator.capture == nil && target.current() == field {
          pendingEdit = (id, field, context, text)
          proposal(Proposal(context.selection, text))
          status("proposal")
          return
        }
        offerCopy(context, text)
      } catch {
        if Task.isCancelled { return }
        switch error {
        case RewriteError.unavailable: status("rewriteUnavailable")
        case RewriteError.timeout: status("rewriteTimeout")
        case RewriteError.length: status("rewriteLength")
        default: status("error")
        }
        play(.error)
      }
    case .text: break
    }
    process(.commandFinished(id))
  }

  private func offerCopy(_ context: Context, _ text: String) {
    proposal(Proposal(context.selection, text, copyOnly: true))
    status("copyOnly")
  }

  private func apply(_ edit: (UUID, Field, Context, String)) {
    let (id, field, context, text) = edit
    pastes[id] = Task {
      defer { pastes[id] = nil }
      guard !Task.isCancelled else { return }
      var result = Paste.blocked
      if coordinator.queue.first?.field == field, let range = context.selectionRange {
        result = await target.replace(text, into: field, selection: context.selection, range: range)
      }
      guard !Task.isCancelled else { return }
      if result == .verified { status("ready"); play(.done) }
      else { offerCopy(context, text) }
      process(.commandFinished(id))
    }
  }
}
