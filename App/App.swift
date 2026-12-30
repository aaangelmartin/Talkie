import AVFoundation
import AppKit
import Capture
import Contracts
import Core
import CoreBluetooth
import Destination
import Interface
import Language
import Persistence
import Session
import ServiceManagement
import ModelAssets
import Triggers

/// Tab reaches every control, whatever the system setting says for other apps.
private final class Application: NSApplication {
  override var isFullKeyboardAccessEnabled: Bool { true }
}

@main @MainActor enum App {
  static func main() {
    let arguments = CommandLine.arguments
    if arguments.dropFirst().first == "--probe" {
      guard [2, 4, 5].contains(arguments.count) else { exit(64) }
      Task {
        do {
          try await Probe.run(arguments)
          exit(0)
        } catch {
          print("XPC probe failed:", error)
          exit(1)
        }
      }
      dispatchMain()
    }
    let app = Application.shared
    let host = Host()
    app.delegate = host
    withExtendedLifetime(host) { app.run() }
  }
}

/// Sends text to the focused app, or to the guide while the user tries their first dictation there.
@MainActor private final class Router: Destination {
  private let base = FocusedDestination()
  private let practice = Field(getpid(), UUID(), Bundle.main.bundleIdentifier ?? "Talkie")
  var practising = false
  var practised: Sink<String> = { _ in }
  var delivered: Sink<String> = { _ in }
  var lost: () -> Void = {}
  func current() -> Field? { practising && NSApp.isActive ? practice : base.current() }
  func observe(_ change: @escaping Sink<Void>) {
    base.observe { [weak self] in
      self?.lost()
      change($0)
    }
  }
  func context(_ field: Field) async -> Context { field == practice ? Context() : await base.context(field) }
  func configure(excluded: Set<String>, electron: Set<String>) {
    base.configure(excluded: excluded, electron: electron)
  }
  func replace(_ text: String, into field: Field, selection: String, range: NSRange) async -> Paste {
    field == practice ? .blocked : await base.replace(text, into: field, selection: selection, range: range)
  }
  func paste(_ text: String, into field: Field) async -> Paste {
    guard field != practice else {
      guard current() == field else { return .blocked }
      practised(text)
      delivered(text)
      return .verified
    }
    let result = await base.paste(text, into: field)
    if result != .blocked { delivered(text) }
    return result
  }
  func deleteLast(in field: Field) -> Bool { field != practice && base.deleteLast(in: field) }
  func pressReturn(in field: Field) { if field != practice { base.pressReturn(in: field) } }
  func enter(_ field: Field) { if field != practice { base.enter(field) } }
  func corrections(_ id: UUID, in field: Field, emit: @escaping Sink<Correction>) {
    if field != practice { base.corrections(id, in: field, emit: emit) }
  }
}

@MainActor private final class Host: NSObject, NSApplicationDelegate {
  private let keyboard = RightCommand()
  private let target = Router()
  private let console = Console()
  private var workspace: Workspace { console.workspace }
  private lazy var feedback = Feedback(workspace)
  private let live = LiveStatus()
  private var download: Task<Void, Never>?
  private var stopObserving: (@MainActor @Sendable () -> Void)?
  private var session: DictationSession!
  private let remote = DJITrigger()
  private var recorder: DefaultRecorder!
  private var tester: DefaultRecorder?
  private var speech: SpeechClient!
  private var store: History!
  private var lexicon: Lexicon?
  private var sleep: NSObjectProtocol?
  private var preferences = Preferences()
  private var base = URL.applicationSupportDirectory.appendingPathComponent("Talkie")
  private var model: URL { base.appendingPathComponent("parakeet-ultra") }
  private var hasModel: Bool { FileManager.default.fileExists(atPath: model.path) }
  private var listening = false, stale = false

  // MARK: Actions

  private func perform(_ action: Action) {
    do {
      switch action {
      case .talk: gesture(.toggle)
      case .accept:
        guard workspace.proposal?.copyOnly == false else { return }
        gesture(.toggle)
      case .discard:
        if workspace.proposal?.copyOnly == true { workspace.proposal = nil } else { gesture(.cancel) }
      case .copy:
        guard let offer = workspace.proposal, offer.copyOnly, copy(offer.replacement) else { return }
        workspace.proposal = nil
      case .send: confirmSend()
      case .dismissNotice: workspace.notice = nil
      case .cancel: gesture(.cancel)
      case .alwaysPill(let on): try save { $0.alwaysPill = on }
      case .language(let language):
        try save { $0.interfaceLanguage = language }
        console.strings.select(language)
      case .reloadLists: reloadLists()
      case .login(let enabled):
        let service = SMAppService.mainApp
        if enabled { try service.register() } else { try service.unregister() }
        workspace.loginApproval = service.status == .requiresApproval
        try save { $0.openAtLogin = enabled }
      case .sounds(let enabled): try save { $0.sounds = enabled }
      case .pause: download?.cancel()
      case .download: startDownload()
      case .microphone(let uid):
        try save(restart: true) { $0.microphone = uid }
        live.start(preferences)
      case .dji(let enabled):
        try save { $0.dji = enabled }
        live.start(preferences)
        if enabled { listenToRemote() } else { silenceRemote() }
      case .literal(let enabled): try save(restart: true) { $0.literal = enabled }
      case .test(let enabled): test(enabled)
      case .practice(let enabled):
        target.practising = enabled
        workspace.practising = enabled
      case .onboarded: try save { $0.onboarded = true }
      case .allow(let permission): allow(permission)
      case .add(let term): try learn(term)
      case .forget(let word):
        try store.remove(word)
        rebuildEngine()
      case .snippet(let name, let text): try save(restart: true) { $0.snippets[name] = text }
      case .style(let app, let style): try save(restart: true) { $0.styles[app] = style }
      case .exclude(let app, let excluded):
        try save(restart: true) {
          if excluded { $0.excluded.insert(app) } else { $0.excluded.remove(app) }
        }
      case .askFirst(let app, let enabled):
        try save(restart: true) {
          if enabled { $0.askFirst.insert(app) } else { $0.askFirst.remove(app) }
        }
      case .forgetApp(let app):
        try save(restart: true) {
          $0.styles[app] = nil
          $0.excluded.remove(app)
          $0.askFirst.remove(app)
        }
      case .copyEntry(let id):
        if let entry = workspace.history.first(where: { $0.audio.id == id }) { _ = copy(entry.text) }
      case .revert(let id, let edit): try revert(id, edit)
      case .clearHistory: try clearHistory()
      case .recover(let id): recover(id)
      case .discardRecovered(let id):
        guard workspace.recovering != id, let clip = workspace.recovered.first(where: { $0.id == id }) else { return }
        try FileManager.default.removeItem(at: clip.file)
        workspace.recovered.removeAll { $0.id == id }
      }
    } catch {
      workspace.preferences = preferences
      workspace.notice = .unsaved
    }
  }
  /// Every setting saves at once. The session reads its settings when it is created, so those that
  /// change how it works replace it as soon as nothing is being dictated.
  private func save(restart: Bool = false, _ change: (inout Preferences) -> Void) throws {
    var next = preferences
    change(&next)
    try store.update(next)
    preferences = next
    workspace.preferences = next
    if restart { restartSession() }
  }
  private func copy(_ text: String) -> Bool {
    NSPasteboard.general.clearContents()
    return NSPasteboard.general.setString(text, forType: .string)
  }
  /// The same request as a second press of the link button, with all its checks.
  private func confirmSend() {
    guard workspace.notice == .confirm else { return }
    var epoch: UInt64 = 1
    if case .connected(let current) = workspace.devices.link { epoch = current }
    else { session.process(.gesture(.connected(epoch))) }
    session.process(.gesture(.link(epoch: epoch, ms: Int(ProcessInfo.processInfo.systemUptime * 1000))))
  }
  private func startDownload() {
    guard download == nil else { return }
    download = Task {
      defer { download = nil }
      do {
        try await ModelDownload().install(at: model) { [weak self] in self?.live.model($0) }
        if workspace.notice == .model { workspace.notice = nil }
      } catch { live.model(Task.isCancelled ? .missing : .failed) }
    }
  }
  /// Opens the microphone only to move the bars. Nothing is kept.
  private func test(_ enabled: Bool) {
    tester?.discard()
    tester = nil
    workspace.testing = false
    workspace.levels = Workspace.flat
    guard enabled, workspace.capture == .idle, !workspace.isDelivering else { return }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Talkie-test")
    let recorder = DefaultRecorder(directory: folder)
    recorder.microphoneUID = preferences.microphone
    do {
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      try recorder.start(UUID()) { [weak self] event in
        guard let self, tester === recorder else { return }
        switch event {
        case .level(_, let value): workspace.level = value
        case .interrupted: test(false)
        case .committed: break
        }
      }
      tester = recorder
      workspace.testing = true
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(10))
        if let self, tester === recorder { test(false) }
      }
    } catch { workspace.notice = .microphone }
  }
  private func allow(_ permission: Permission) {
    let pane: String
    switch permission {
    case .microphone:
      if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
        return AVCaptureDevice.requestAccess(for: .audio) { _ in }
      }
      pane = "Privacy_Microphone"
    case .accessibility:
      _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
      return
    case .bluetooth:
      if CBManager.authorization == .notDetermined { return listenToRemote() }
      pane = "Privacy_Bluetooth"
    }
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) {
      NSWorkspace.shared.open(url)
    }
  }

  // MARK: Words and history

  private func learn(_ term: Term) throws {
    try store.upsert(term)
    // Two votes, as when the user corrects the same word twice, so "sounds like" really applies.
    for sound in term.spoken { for _ in 0..<2 { try store.learn(Correction(UUID(), sound, term.word)) } }
    rebuildEngine()
  }
  private func engine() throws -> Engine { Engine(learned: Learned(try store.corrections()), lexicon: lexicon) }
  private func rebuildEngine() {
    do {
      session.replaceEngine(try engine())
      refreshTerms(try store.terms())
    } catch { workspace.notice = .unsaved }
  }
  private func refreshTerms(_ terms: [Term]) {
    workspace.terms = terms
    guard let log = try? store.corrections() else { return }
    let dates = Dictionary(workspace.history.map { ($0.audio.id, $0.date) }) { first, _ in first }
    workspace.learned = Dictionary(uniqueKeysWithValues: terms.filter { $0.source == .learned }.compactMap { term in
      Learned.lessons(term.word, in: log).compactMap { dates[$0.id] }.max().map { (term.word, $0) }
    })
  }
  private func reloadLists() {
    let lists = Lexicon.load()
    lexicon = lists
    live.languageLimited(lists.status != .ready)
    rebuildEngine()
  }
  private func revert(_ id: UUID, _ edit: Int) throws {
    guard let i = workspace.history.firstIndex(where: { $0.audio.id == id }) else { return }
    let entry = workspace.history[i]
    let revision = Revision(text: entry.text, edits: entry.edits).reverting(edit)
    let next = Entry(entry.audio, entry.original, revision.text, entry.app, date: entry.date,
      kind: entry.kind, edits: revision.edits, outcome: entry.outcome)
    try store.save(next)
    workspace.history[i] = next
  }
  /// Audio goes with the text, or it would come back as an interrupted dictation.
  private func clearHistory() throws {
    let active = session.active
    for id in try store.clear() where !active.contains(id) {
      try? FileManager.default.removeItem(at: base.appendingPathComponent(id.uuidString + ".pcm"))
    }
    workspace.history = []
  }
  /// Transcribe kept audio again. The text only goes to history.
  private func recover(_ id: UUID) {
    guard workspace.recovering == nil, hasModel, let clip = workspace.recovered.first(where: { $0.id == id })
    else { return }
    workspace.recovering = id
    Task {
      defer { workspace.recovering = nil }
      do {
        let engine = try engine()
        let words = Array(engine.words(Context(), vocabulary: try store.vocabulary(), app: "").prefix(30))
        let speech = try await speech.transcribe(clip, words: words)
        let (intent, edits) = engine.analyze(speech, context: Context(), words: words, app: "", preferences: preferences)
        var entry = Entry(clip, speech, speech.plain, "", outcome: .recovered)
        if case .text(let text) = intent { entry = Entry(clip, speech, text, "", edits: edits, outcome: .recovered) }
        try store.save(entry)
        workspace.history.insert(entry, at: 0)
        workspace.recovered.removeAll { $0.id == id }
        if entry.text.allSatisfy(\.isWhitespace) { workspace.notice = .silence }
      } catch { workspace.notice = .untranscribed }
    }
  }
  // Orphans are available for an explicit retry only. They never enter the delivery queue.
  private func findRecovered() {
    do { workspace.recovered = try store.maintainAudio(in: base, excluding: session.active) }
    catch { workspace.status = "error" }
  }
  private func maintain() {
    findRecovered()
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.maintain() }
  }

  // MARK: Session and inputs

  private func makeSession() throws {
    // The session always reports its tones, because they also drive the pill. The setting only mutes them.
    var preferences = preferences
    preferences.sounds = true
    let session = DictationSession(
      preferences, recorder: recorder, speech: speech, target: target, engine: try engine(), store: store)
    session.status = { [weak self] in
      self?.feedback.status($0)
      if $0 == "error" { DispatchQueue.main.async { self?.findRecovered() } }
    }
    session.sound = { [weak self] in
      if self?.preferences.sounds == true { StartCue.play($0) }
      self?.feedback.tone($0)
    }
    session.pending = { [weak self] in self?.keyboard.pending = $0 }
    session.level = { [weak self] in self?.workspace.level = $0 }
    session.phases = { [weak self] in self?.feedback.phases($0, $1, $2) }
    session.queued = { [weak self] count in
      self?.feedback.queued(count)
      if self?.stale == true { DispatchQueue.main.async { self?.restartSession() } }
    }
    session.saved = { [weak self] in self?.feedback.saved($0) }
    // With nowhere to type, the words wait on the clipboard as well as in the history.
    session.unpasted = { [weak self] in _ = self?.copy($0) }
    session.proposal = { [weak self] in self?.workspace.proposal = $0 }
    session.progress = { [weak self] in self?.live.model($0) }
    self.session = session
    if case .connected(let epoch) = workspace.devices.link { session.process(.gesture(.connected(epoch))) }
  }
  private func restartSession() {
    guard session.active.isEmpty, workspace.capture == .idle, workspace.queued == 0, workspace.proposal == nil
    else {
      stale = true
      return
    }
    stale = false
    do { try makeSession() } catch { workspace.notice = .unsaved }
  }
  private func gesture(_ gesture: Gesture, at time: Int? = nil) {
    if case .connected = gesture {} else if !hasModel {
      if gesture == .toggle || gesture == .release { feedback.status("download") }
      return
    }
    if gesture == .press || gesture == .toggle { test(false) }
    feedback.gesture(gesture)
    session.process(.gesture(gesture), at: time)
    feedback.after(gesture)
  }
  private func listenToRemote() {
    guard preferences.dji, workspace.devices.grants[.accessibility] == .allowed, !remote.enabled else { return }
    do {
      try remote.start { [weak self] gesture in
        if case .connected(let epoch) = gesture { self?.live.link(.connected(epoch: epoch)) }
        self?.gesture(gesture)
      }
      remote.enabled = true
    } catch { live.link(.failed) }
  }
  private func silenceRemote() {
    remote.enabled = false
    remote.stop()
    live.link(.disabled)
  }
  /// Called again until macOS grants Accessibility, so there is no need to reopen the app.
  private func listen() {
    guard !listening, AXIsProcessTrusted() else { return }
    do {
      try keyboard.start { [weak self] gesture in
        let time = self?.keyboard.eventMS
        DispatchQueue.main.async {
          guard let self, self.session.accepts(keyboard: gesture) else { return }
          self.gesture(gesture, at: time)
        }
      }
      listening = true
    } catch { return }
    listenToRemote()
  }
  private func look() {
    let microphone: Grant = switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: .allowed
    case .notDetermined: .unasked
    default: .denied
    }
    let bluetooth: Grant = switch CBManager.authorization {
    case .allowedAlways: .allowed
    case .notDetermined: .unasked
    default: .denied
    }
    live.grants([
      .microphone: microphone, .accessibility: AXIsProcessTrusted() ? .allowed : .unasked, .bluetooth: bluetooth,
    ])
    listen()
  }
  /// Permissions have no notification. Look every second while a window shows them, and otherwise
  /// only while one is missing.
  private func keepLooking() {
    let watched = console.isWatched
    if watched || !workspace.devices.grants.filter({ $0.key != .bluetooth && $0.value != .allowed }).isEmpty { look() }
    if watched { prepare() }
    DispatchQueue.main.asyncAfter(deadline: .now() + (watched ? 1 : 5)) { [weak self] in self?.keepLooking() }
  }
  /// What a window needs and the idle app does not keep fresh.
  private func prepare() {
    if let terms = try? store.terms(), terms != workspace.terms { refreshTerms(terms) }
    var names = workspace.apps
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
      if let id = app.bundleIdentifier, let name = app.localizedName { names[id] = name }
    }
    let used = Set(workspace.history.map(\.app)).union(preferences.styles.keys).union(preferences.excluded)
      .union(preferences.askFirst)
    for id in used where names[id] == nil {
      guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { continue }
      names[id] = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
    if names != workspace.apps { workspace.apps = names }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    do {
      let probe = CommandLine.arguments.contains("--idle")
      if probe { base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
      try FileManager.default.createDirectory(
        at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      store = try History(base.appendingPathComponent("history.sqlite"))
      preferences = try store.preferences()
      console.strings.select(preferences.interfaceLanguage)
      workspace.preferences = preferences
      workspace.perform = { [weak self] in self?.perform($0) }
      recorder = DefaultRecorder(directory: base)
      speech = SpeechClient(model: model)
      stopObserving = live.observe { [weak self] in self?.workspace.devices = $0 }
      if hasModel { live.model(.ready) }
      try makeSession()
      live.languageLimited(try engine().status != .ready)
      feedback.settled = { [weak self] in
        do { try self?.store.save($0) } catch { self?.workspace.notice = .unsaved }
      }
      target.delivered = { [weak self] in self?.feedback.delivered($0) }
      target.practised = { [weak self] in self?.workspace.practice = $0 }
      target.lost = { [weak self] in self?.feedback.focusLost() }
      keyboard.onState = { [weak self] in self?.live.commandReturn($0) }
      remote.isHeard = { [weak self] address in
        self?.workspace.devices.microphones.contains { DJITrigger.input($0.id, belongsTo: address) } == true
      }
      remote.onConnection = { [weak self] connected in
        guard !connected else { return }
        if self?.preferences.dji == true { self?.live.link(.disconnected) }
        self?.session.process(.remoteDisconnected)
      }
      remote.onBlocked = { [weak self] blocked in
        if self?.preferences.dji == true { self?.live.link(blocked ? .busy : .searching) }
      }
      console.prepare = { [weak self] in
        self?.look()
        self?.prepare()
      }
      console.start()
      sleep = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.test(false)
          self?.feedback.sleeping()
          self?.session.process(.sleep)
        }
      }
      if probe { return measureIdle() }
      let login = SMAppService.mainApp.status
      workspace.loginApproval = login == .requiresApproval
      preferences.openAtLogin = login == .enabled || workspace.loginApproval
      workspace.preferences = preferences
      workspace.history = try store.history()
      live.start(preferences)
      maintain()
      look()
      keepLooking()
      if !preferences.onboarded { console.showGuide() }
    } catch { workspace.notice = .unsaved }
  }
  /// `--idle` measures the app at rest. `--idle windows` first draws and releases every window
  /// without putting any of them on screen.
  private func measureIdle() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
      print("Idle", Footprint())
      guard CommandLine.arguments.contains("windows") else { return finish() }
      for round in 1...3 {
        autoreleasepool { console.rehearse() }
        print("Drawn", round, Footprint())
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in
        print("Idle after windows", Footprint())
        finish()
      }
    }
  }
  private func finish() {
    try? FileManager.default.removeItem(at: base)
    NSApp.terminate(nil)
  }
}
