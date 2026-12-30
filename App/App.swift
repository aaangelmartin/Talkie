import AppKit
import Capture
import Contracts
import Core
import Destination
import Interface
import Language
import Persistence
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
  private let engine = Literal()
  private var coordinator = Coordinator()
  private var recorder: DefaultRecorder!
  private var speech: SpeechClient!
  private var store: History!
  private var work = [UUID: Task<Void, Never>]()
  private var pastes = [UUID: Task<Void, Never>]()
  private var apps = [UUID: String]()
  private var sleep: NSObjectProtocol?
  private var preferences = Preferences()
  private var recovered = [Audio]()

  // Orphans are available for an explicit retry only. They never enter the delivery queue.
  private func maintain(_ base: URL) {
    var active = Set(work.keys)
    if let id = coordinator.capture?.id { active.insert(id) }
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
      coordinator = Coordinator(preferences)
      recorder = DefaultRecorder(directory: base)
      speech = SpeechClient(model: base.appendingPathComponent("parakeet-ultra"))
      target.observe { [weak self] _ in self?.process(.lostFocus) }
      sleep = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated { self?.process(.sleep) }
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
      try keyboard.start { [weak self] gesture in
        let time = self?.keyboard.eventMS
        DispatchQueue.main.async { self?.process(.gesture(gesture), at: time) }
      }
    } catch { menu.show("error") }
  }

  private func process(_ event: Event, at time: Int? = nil) {
    let field: Field?
    switch event {
    case .lostFocus, .sleep: field = nil
    default: field = target.current()
    }
    let effects = coordinator.handle(
      event, at: time ?? Int(ProcessInfo.processInfo.systemUptime * 1000), field: field)
    keyboard.pending = coordinator.capture != nil || !coordinator.queue.isEmpty
    for effect in effects {
      switch effect {
      case .open(let id):
        apps[id] = field?.bundleID
        do {
          try recorder.start(id) { [weak self] event in
            if case .interrupted(let id) = event { self?.process(.interrupted(id)) }
          }
          menu.show("recording")
          process(.opened(id))
          Task { try? await speech.prepare() }
          DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
            if self?.coordinator.capture?.id == id { self?.process(.tick) }
          }
        } catch {
          apps[id] = nil
          process(.closed(id, nil))
          menu.show("error")
        }
      case .close(let id):
        menu.show("ready")
        let audio = recorder.finish()
        process(.closed(id, audio))
        if audio?.samples ?? 0 == 0 {
          apps[id] = nil
          menu.show("error")
        }
      case .discard(let id):
        recorder.discard()
        apps[id] = nil
        menu.show("ready")
      case .cancel(let id):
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
          if !Task.isCancelled { process(.pasted(id, result)) }
        }
      case .enter(_, let field): target.enter(field)
      case .savedOnly: menu.show("saved")
      case .confirm: menu.show("confirm")
      }
    }
    if coordinator.capture != nil { menu.show("recording") }
  }
  private func recognize(_ audio: Audio, app: String) {
    let id = audio.id
    work[id] = Task {
      defer { work[id] = nil }
      do {
        let speechResult = try await speech.transcribe(audio, words: [])
        try Task.checkCancellation()
        guard
          case .text(let text) = engine.interpret(
            speechResult, context: Context(), words: [], app: app, preferences: preferences)
        else { throw CocoaError(.coderInvalidValue) }
        try store.save(Entry(audio, speechResult, text, app))
        process(.recognized(id, text))
      } catch {
        if !Task.isCancelled {
          menu.show("error")
          process(.recognized(id, nil))
        }
      }
    }
  }
}
