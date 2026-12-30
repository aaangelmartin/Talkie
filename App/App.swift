import AppKit
import Capture
import Contracts
import Core
import Destination
import Interface
import Language
import Persistence
import Session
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
  private let live = LiveStatus()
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
    do { recovered = try store.maintainAudio(in: base, excluding: active) } catch {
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
          self.menu.strings.select(language)
        } catch { self.menu.show("error") }
      }
      recorder = DefaultRecorder(directory: base)
      speech = SpeechClient(model: base.appendingPathComponent("parakeet-ultra"))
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
      session.cue = { StartCue.play() }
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
      maintain(base)
      guard AXIsProcessTrusted() else {
        menu.show("permissions")
        return
      }
      live.start(preferences)
      if preferences.dji {
        try remote.start { [weak self] gesture in
          if case .connected(let epoch) = gesture { self?.live.link(.connected(epoch: epoch)) }
          self?.session.process(.gesture(gesture))
        }
        remote.enabled = true
      }
      try keyboard.start { [weak self] gesture in
        let time = self?.keyboard.eventMS
        DispatchQueue.main.async { self?.session.process(.gesture(gesture), at: time) }
      }
    } catch { menu.show("error") }
  }

}
