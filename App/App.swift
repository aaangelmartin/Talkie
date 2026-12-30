import AppKit
import Capture
import Contracts
import Core
import Destination
import Interface
import Language
import Persistence
import Session
import ServiceManagement
import ModelAssets
import Triggers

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
    let app = NSApplication.shared
    let host = Host()
    app.delegate = host
    withExtendedLifetime(host) { app.run() }
  }
}

@MainActor private final class Host: NSObject, NSApplicationDelegate {
  private let keyboard = RightCommand()
  private let target = FocusedDestination()
  private let menu = Menu()
  private var workspace: Workspace { menu.workspace }
  private let live = LiveStatus()
  private var download: Task<Void, Never>?
  private var stopObserving: (@MainActor @Sendable () -> Void)?
  private func perform(_ action: Action, model: URL) {
    do {
      switch action {
      case .talk:
        guard FileManager.default.fileExists(atPath: model.path) else { menu.show("download"); return }
        session.process(.gesture(.toggle))
      case .accept:
        guard workspace.proposal?.copyOnly == false else { return }
        session.process(.gesture(.toggle))
      case .discard:
        if workspace.proposal?.copyOnly == true {
          workspace.proposal = nil
          menu.show("ready")
        } else { session.process(.gesture(.cancel)) }
      case .copy:
        guard let offer = workspace.proposal, offer.copyOnly else { return }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(offer.replacement, forType: .string) else {
          menu.show("error")
          return
        }
        workspace.proposal = nil
        menu.show("ready")
      case .language(let language): menu.choose?(language)
      case .reloadLists: menu.retryLanguage?()
      case .login(let enabled):
        let service = SMAppService.mainApp
        if enabled { try service.register() } else { try service.unregister() }
        workspace.loginApproval = service.status == .requiresApproval
        if workspace.loginApproval { menu.show("approval") }
        preferences.openAtLogin = enabled
        try store.update(preferences)
      case .sounds(let enabled):
        preferences.sounds = enabled
        try store.update(preferences)
        session.sounds(enabled)
      case .pause: download?.cancel()
      case .download:
        guard download == nil else { return }
        download = Task {
          defer { download = nil }
          do {
            try await ModelDownload().install(at: model) { [weak self] in self?.live.model($0) }
            menu.show("ready")
          } catch {
            if Task.isCancelled { live.model(.missing) }
            else { live.model(.failed); menu.show("downloadError") }
          }
        }
      }
      workspace.preferences = preferences
      menu.render()
    } catch { menu.show("error") }
  }
  private var session: DictationSession!
  private let remote = DJITrigger()
  private var recorder: DefaultRecorder!
  private var speech: SpeechClient!
  private var store: History!
  private var sleep: NSObjectProtocol?
  private var preferences = Preferences()
  private var recovered = [Audio]()

  // Orphans are available for an explicit retry only. They never enter the delivery queue.
  private func maintain(_ base: URL) {
    let active = session.active
    do {
      recovered = try store.maintainAudio(in: base, excluding: active)
      workspace.recovered = recovered
    } catch {
      menu.show("error")
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.maintain(base) }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    do {
      let probe = CommandLine.arguments.contains("--idle")
      let base =
        probe
        ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        : URL.applicationSupportDirectory.appendingPathComponent("Talkie")
      try FileManager.default.createDirectory(
        at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      store = try History(base.appendingPathComponent("history.sqlite"))
      let corrections = try store.corrections()
      let before = probe ? Footprint().physical : nil
      let engine = Engine(learned: Learned(corrections))
      if let before { print("Engine initialization MB", Footprint().physical - before) }
      preferences = try store.preferences()
      menu.strings.select(preferences.interfaceLanguage)
      menu.choose = { [weak self] language in
        guard let self else { return }
        do {
          var next = self.preferences
          next.interfaceLanguage = language
          try self.store.update(next)
          self.preferences = next
          self.workspace.preferences = next
          self.menu.strings.select(language)
        } catch { self.menu.show("error") }
      }
      recorder = DefaultRecorder(directory: base)
      let model = base.appendingPathComponent("parakeet-ultra")
      speech = SpeechClient(model: model)
      workspace.preferences = preferences
      workspace.perform = { [weak self] in self?.perform($0, model: model) }
      stopObserving = live.observe { [weak self] in
        self?.workspace.devices = $0
        self?.menu.render()
      }
      if FileManager.default.fileExists(atPath: model.path) { live.model(.ready) }
      session = DictationSession(
        preferences, recorder: recorder, speech: speech, target: target, engine: engine,
        store: store)
      live.languageLimited(engine.status != .ready)
      menu.languageLimited = engine.status != .ready
      menu.retryLanguage = { [weak self] in
        guard let self else { return }
        do {
          let lists = Lexicon.load()
          let learned = Learned(try store.corrections(), lexicon: lists)
          let next = Engine(learned: learned, lexicon: lists)
          session.replaceEngine(next)
          live.languageLimited(next.status != .ready)
          menu.languageLimited = next.status != .ready
        } catch { menu.show("error") }
      }
      session.status = { [weak self] key in self?.menu.show(key) }
      keyboard.onState = { [weak self] state in
        self?.live.commandReturn(state)
        self?.menu.shortcutUnavailable = state == .unavailable
      }
      session.pending = { [weak self] flag in self?.keyboard.pending = flag }
      session.sound = { StartCue.play($0) }
      session.level = { [weak self] in self?.workspace.level = $0 }
      session.phases = { [weak self] capture, delivery, interrupted in
        self?.workspace.capture = capture
        self?.workspace.delivery = delivery
        self?.workspace.interrupted = interrupted
        if capture == .idle { self?.workspace.level = 0 }
      }
      session.queued = { [weak self] in self?.workspace.queued = $0 }
      session.saved = { [weak self] in self?.workspace.history.insert($0, at: 0) }
      session.proposal = { [weak self] in
        self?.workspace.proposal = $0
        self?.menu.render()
      }
      session.progress = { [weak self] in self?.live.model($0) }
      remote.onConnection = { [weak self] connected in
        self?.menu.connected = connected
        if !connected {
          self?.live.link(.disconnected)
          self?.session.process(.remoteDisconnected)
        }
      }

      sleep = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated { self?.session.process(.sleep) }
      }
      if probe {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
          print("Idle", Footprint())
          try? FileManager.default.removeItem(at: base)
          NSApp.terminate(nil)
        }
        return
      }
      let login = SMAppService.mainApp.status
      workspace.loginApproval = login == .requiresApproval
      preferences.openAtLogin = login == .enabled || workspace.loginApproval
      workspace.preferences = preferences
      workspace.history = try store.history()
      menu.render()
      maintain(base)
      guard AXIsProcessTrusted() else {
        menu.show("permissions")
        return
      }
      live.start(preferences)
      if preferences.dji {
        try remote.start { [weak self] gesture in
          if case .connected(let epoch) = gesture { self?.live.link(.connected(epoch: epoch)) }
          if !FileManager.default.fileExists(atPath: model.path) {
            if case .connected = gesture { self?.session.process(.gesture(gesture)) }
            else { self?.menu.show("download") }
            return
          }
          self?.session.process(.gesture(gesture))
        }
        remote.enabled = true
      }
      try keyboard.start { [weak self] gesture in
        let time = self?.keyboard.eventMS
        DispatchQueue.main.async {
          guard FileManager.default.fileExists(atPath: model.path) else {
            self?.menu.show("download")
            return
          }
          self?.session.process(.gesture(gesture), at: time)
        }
      }
    } catch { menu.show("error") }
  }

}
