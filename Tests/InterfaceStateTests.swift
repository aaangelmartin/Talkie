import AppKit
import Contracts
import Core
import Foundation
import Harness
import Language
import Persistence
import Session
import SwiftUI
@testable import Interface

@MainActor func interfaceStateTests() throws {
  var prefs = try JSONDecoder().decode(Preferences.self, from: Data(#"{"literal":true}"#.utf8))
  precondition(
    prefs.literal && prefs.interfaceLanguage == .english && prefs.sounds && !prefs.openAtLogin)
  prefs.sounds = false
  prefs.openAtLogin = true
  prefs.triggerDevice = "remote"
  for language in InterfaceLanguage.allCases {
    prefs.interfaceLanguage = language
    let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    precondition(restored == prefs)
  }
  let localization = Localization(
    root: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
      "Interface"))
  var titles = [String]()
  localization.onChange = { [weak localization] in titles.append(localization?.text("ready") ?? "")
  }
  localization.select(.spanish)
  localization.select(.english)
  precondition(titles == ["Listo", "Ready"])
  for example in Preview.allCases {
    let w = example.make()
    precondition(localization.text(w.status) != w.status)
    w.perform(.talk)
  }
  let fake = Status()
  let source: any InterfaceStatus = fake
  var seen = [InterfaceState]()
  let stop = source.observe { seen.append($0) }
  fake.state.microphones = [Device("input", name: "Mic", state: .active)]
  fake.state.triggers = [Device("remote", name: "DJI", state: .selected)]
  fake.state.languageLimited = true
  fake.state.link = .connected(epoch: 1)
  fake.state.model = .downloading(received: 10, total: 20)
  stop()
  precondition(seen.first == InterfaceState() && seen.last == fake.state && seen.count == 6)
  fake.state.model = .ready
  precondition(seen.count == 6)
  try conformance()
  try drawing()
  print("PASS v1.6 preferences, interface status, words and panels")
}

/// The same words and history rules for the simulator and SQLite.
@MainActor private func conformance() throws {
  let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  for store: any Store in [Memory() as any Store, try History(file)] {
    try store.upsert(Term("Supabase", source: .manual, spoken: ["supa base"]))
    for _ in 0..<3 { try store.learn(Correction(UUID(), "ritmi", "README")) }
    var words = try store.terms()
    precondition(words.map(\.word) == ["README", "Supabase"] && words[0].source == .learned)
    try store.remove("README")
    try store.remove("Supabase")
    words = try store.terms()
    precondition(words.isEmpty)
    let id = UUID()
    var entry = Entry(Audio(id, file, 1), Transcript("plain"), "edited", "test")
    try store.save(entry)
    entry.outcome = .switched
    try store.save(entry)
    let saved = try store.history()
    precondition(saved == [entry] && saved[0].outcome == .switched)
    let cleared = try store.clear()
    let rest = try store.history()
    precondition(cleared == [id] && rest.isEmpty)
  }
  let old = #"{"audio":{"id":"00000000-0000-0000-0000-000000000001","file":"file:///a","samples":1,"incomplete":false},"original":{"plain":"a"},"text":"a","app":"b","date":0,"kind":"dictation"}"#
  let decoded = try JSONDecoder().decode(Entry.self, from: Data(old.utf8))
  precondition(decoded.outcome == nil)
}

@MainActor private func drawing() throws {
  let w = Workspace()
  precondition(PillState(w) == nil)
  for notice in Notice.allCases {
    w.notice = notice
    precondition(PillState(w)?.recording == false)
  }
  for (notice, stays) in [(Notice.pasted, 0.9), (.cancelled, 0.9), (.confirm, nil), (.saved, 4), (.disconnected, nil)] {
    w.notice = notice
    precondition(PillState(w)?.stays == stays)
  }
  // An open microphone always wins over an older message.
  w.capture = .recording
  precondition(PillState(w)?.recording == true && StatusIcon.state(w) == .recording && w.started != nil)
  w.level = 0.25
  precondition(w.levels.count == 18 && w.levels.last! > 0.5 && w.levels.first == 0)
  w.capture = .idle
  precondition(w.started == nil && w.levels == Workspace.flat)
  w.devices.model = .ready
  w.devices.grants = [.microphone: .denied]
  precondition(w.lamp == .off && StatusIcon.state(w) == .attention)

  _ = NSApplication.shared
  // Walking through the guide never opens the microphone: only a press does.
  for step in 1...6 {
    let guide = Workspace()
    guide.devices.grants = [.microphone: .allowed, .accessibility: .allowed]
    guide.devices.model = .ready
    var asked = [String]()
    guide.perform = { asked.append("\($0)") }
    let host = CaseWindow(GuideView(guide, Localization(), step: step) {}, size: NSSize(width: 520, height: 577), resizes: false)
    host.layoutIfNeeded()
    host.displayIfNeeded()
    RunLoop.main.run(until: Date() + 0.05)
    precondition(asked.contains("practice(\(step == 4 || step == 5))"), "Step \(step) did not appear: \(asked)")
    precondition(!asked.contains("test(true)") && !asked.contains("talk"), "Step \(step) opened the microphone")
    host.close()
  }
  // The buttons are the ones of macOS, centred in the cap at any window size.
  let window = CaseWindow(Color.clear, size: NSSize(width: 700, height: 413), resizes: true)
  func centres() -> [CGPoint] {
    window.buttons.map { button in
      let frame = button.convert(button.bounds, to: nil)
      return CGPoint(x: frame.midX, y: window.frame.height - frame.midY)
    }
  }
  window.layoutIfNeeded()
  let expected = centres()
  precondition(expected.count == 3 && expected.allSatisfy { abs($0.y - 20) <= 1 }, "\(centres())")
  window.setContentSize(NSSize(width: 700, height: 600))
  window.layoutIfNeeded()
  window.displayIfNeeded()
  precondition(centres() == expected && !window.isVisible, "\(centres())")
  let close = window.buttons[0]
  precondition(close.cell?.accessibilitySubrole() == .closeButton)
  var closed = false
  let token = NotificationCenter.default.addObserver(
    forName: NSWindow.willCloseNotification, object: window, queue: nil) { _ in MainActor.assumeIsolated { closed = true } }
  close.performClick(nil)
  NotificationCenter.default.removeObserver(token)
  precondition(closed, "The close button must close the window")
  window.close()
  let floating = Floating(NSView(), finish: .pillBody, radius: Radius.pill, level: .statusBar)
  let panel = floating.panel
  precondition(!panel.canBecomeKey && !panel.canBecomeMain && panel.styleMask.contains(.nonactivatingPanel) && !panel.isVisible)
}

/// The host's wiring, with the real session and simulated devices.
@MainActor func feedbackTests() async throws {
  let w = Workspace(), feedback = Feedback(w)
  let voice = Voice(), editor = Editor(), microphone = Microphone()
  editor.field = Field(42, UUID(), "notes")
  let session = DictationSession(
    Preferences(), recorder: microphone, speech: voice, target: editor, engine: Engine(), store: Memory(),
    rewriter: Echo(), clock: { 0 })
  session.status = { feedback.status($0) }
  session.sound = { feedback.tone($0) }
  session.phases = { feedback.phases($0, $1, $2) }
  session.queued = { feedback.queued($0) }
  session.saved = { feedback.saved($0) }
  session.level = { w.level = $0 }
  session.proposal = { w.proposal = $0 }
  editor.willPaste = { if let text = w.history.first?.text { feedback.delivered(text) } }
  func send(_ gesture: Contracts.Gesture, at time: Int = 0) {
    feedback.gesture(gesture)
    session.process(.gesture(gesture), at: time)
    feedback.after(gesture)
  }
  func settle() async throws {
    let end = ContinuousClock.now + .seconds(3)
    while w.queued > 0 && w.proposal == nil && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(2)) }
  }
  var handed = [String]()
  session.unpasted = { handed.append($0) }
  await voice.say("Hello there.")
  send(.press)
  precondition(w.held && w.capture == .recording && w.notice == nil)
  send(.release, at: 100)
  precondition(!w.held && w.capture == .recording)
  send(.press, at: 200)
  send(.release, at: 900)
  precondition(w.isBusy)
  try await settle()
  precondition(w.notice == .pasted && w.history.first?.outcome == .pasted)

  // Another shortcut is not a cancellation; Esc is.
  w.notice = nil
  send(.press, at: 1000)
  send(.chord, at: 1010)
  precondition(w.capture == .idle && w.notice == nil)
  send(.toggle, at: 2000)
  send(.cancel, at: 2100)
  precondition(w.notice == .cancelled)

  // The click waits until the key cannot be another shortcut, and answers before the microphone.
  var heard = [Tone]()
  session.sound = { heard.append($0); feedback.tone($0) }
  send(.press, at: 2200)
  precondition(!heard.contains(.press))
  send(.release, at: 2300)
  precondition(heard.first == .press)
  w.practising = true
  send(.cancel, at: 2600)
  w.practising = false
  precondition(w.tried == [.cancel] && w.capture == .idle)
  heard = []
  send(.press, at: 2700)
  send(.chord, at: 2720)
  precondition(!heard.contains(.press))
  w.notice = nil
  w.preferences.alwaysPill = true
  precondition(PillState(w)?.resting == true && PillState(w)?.cancels == false)
  w.preferences.alwaysPill = false
  precondition(PillState(w) == nil)
  session.sound = { feedback.tone($0) }

  await voice.say("  ")
  send(.toggle, at: 3000)
  send(.toggle, at: 3500)
  try await settle()
  precondition(w.notice == .silence && w.history.count == 1)

  await voice.say("Keep this.")
  send(.toggle, at: 4000)
  send(.toggle, at: 4500)
  feedback.focusLost()
  editor.field = Field(43, UUID(), "other")
  try await settle()
  precondition(w.notice == .saved && w.history.first?.outcome == .switched)
  precondition(handed == ["Keep this."], "\(handed)")  // And only what was not typed.

  send(.toggle, at: 5000)
  microphone.prepareForSleep()
  send(.toggle, at: 5500)
  try await settle()
  precondition(w.notice == .disconnected)

  editor.pasteResult = .unverified
  send(.toggle, at: 6000)
  send(.toggle, at: 6500)
  try await settle()
  precondition(w.notice == .pasted)  // Nobody asked to send, so nothing waits for a tap.
  send(.toggle, at: 6600)
  send(.send, at: 6900)
  try await settle()
  precondition(w.notice == .confirm)
  // What the pill sends when it is tapped without a DJI.
  let returns = editor.physicalReturns
  session.process(.gesture(.connected(1)), at: 7000)
  session.process(.gesture(.link(epoch: 1, ms: 7000)), at: 7000)
  precondition(editor.physicalReturns == returns + 1 && w.notice == .sent)

  editor.field = nil
  w.notice = nil
  send(.toggle, at: 8000)
  precondition(w.capture == .idle && w.notice == .field)
  print("PASS pill feedback over the real session")
}
