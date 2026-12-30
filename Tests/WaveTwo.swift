import Contracts
import Core
import Foundation
import Harness
import Language
import ModelAssets
import Rewrite
import Session

@MainActor func waveTwoTests() async throws {
  for tone in Tone.allCases {
    let samples = tone.samples()
    precondition(samples.count < 14400 && samples.first == 0 && samples.last == 0)
    let peak = samples.map { abs(Int($0)) }.max() ?? 0
    precondition((6000...6500).contains(peak) && samples == tone.samples())
    // Contacts and static, never a note: no steady pitch survives half a cue later.
    let late = samples.dropFirst(samples.count / 3).prefix(1440).map(Double.init)
    let power = late.reduce(0) { $0 + $1 * $1 }
    let echo = (55..<240).map { lag in
      zip(late, late.dropFirst(lag)).reduce(0) { $0 + $1.0 * $1.1 }
    }.max() ?? 0
    precondition(tone == .error || tone == .cancel || echo < power * 0.8)
  }
  precondition(Set(Tone.allCases.map { $0.samples() }).count == Tone.allCases.count)
  do {
    _ = try await LocalRewrite.bounded(timeout: .milliseconds(5)) {
      try await Task.sleep(for: .seconds(30))
      return "late"
    }
    fatalError()
  } catch RewriteError.timeout {}
  let cancelled = Task {
    try await LocalRewrite.bounded { try await Task.sleep(for: .seconds(10)); return "late" }
  }
  cancelled.cancel()
  do { _ = try await cancelled.value; fatalError() } catch is CancellationError {}

  let liveField = Field(42, UUID(), "notes")
  for age in [0, 1000] {
    var state = Coordinator()
    let id = UUID()
    @discardableResult func issue(_ event: Event) -> [Effect] {
      state.handle(event, at: 1000, field: liveField, nextID: id)
    }
    issue(.gesture(.toggle))
    issue(.gesture(.toggle))
    issue(.closed(id, Audio(id, URL(fileURLWithPath: "/virtual/clip"), 10)))
    issue(.recognized(id, "send it"))
    let outcome = issue(.spokenSend(id, recognizedAt: 1000 - age))
    if age == 0 {
      guard case .pressReturn(liveField)? = outcome.first else { fatalError() }
    } else {
      guard case .savedOnly(id)? = outcome.first else { fatalError() }
    }
    precondition(issue(.spokenSend(id, recognizedAt: 1000)).isEmpty)
  }
  let voice = Voice(), editor = Editor(), memory = Memory()
  let field = Field(42, UUID(), "notes")
  editor.field = field
  let session = DictationSession(Preferences(), recorder: Microphone(), speech: voice,
    target: editor, engine: Engine(), store: memory, rewriter: Echo(), clock: { 0 })
  var count = 0, proposal: Proposal?, status = "", tones = [Tone]()
  session.queued = { count = $0 }
  session.proposal = { proposal = $0 }
  session.status = { status = $0 }
  session.sound = { tones.append($0) }
  func settle() async throws {
    let end = ContinuousClock.now + .seconds(3)
    while count > 0 && proposal == nil && ContinuousClock.now < end {
      try await Task.sleep(for: .milliseconds(2))
    }
    precondition(count == 0 || proposal != nil)
  }
  func dictate(_ phrase: String) async throws {
    await voice.say(phrase)
    session.process(.gesture(.toggle))
    session.process(.gesture(.toggle))
    try await settle()
  }
  try await dictate("Hello.")
  try await dictate("Borra eso.")
  precondition(editor.text.isEmpty && status == "deleted")
  try await dictate("Delete that.")
  precondition(status == "deleteUnavailable")
  try await dictate("Nueva línea.")
  try await dictate("Send it.")
  precondition(editor.text == "\n\n" && editor.physicalReturns == 1)
  try await dictate("Hello.")
  let original = editor.text
  editor.selectionRange = NSRange(location: 2, length: 5)
  try await dictate("Rewrite this.")
  precondition(proposal?.original == "Hello" && editor.text == original)
  session.process(.gesture(.cancel))
  precondition(proposal == nil && count == 0 && editor.text == original)
  try await dictate("Reescríbelo.")
  editor.selectionRange = NSRange(location: 1, length: 5)
  session.process(.gesture(.press))
  try await settle()
  precondition(editor.text == original && proposal?.copyOnly == true)
  proposal = nil
  editor.selectionRange = NSRange(location: 2, length: 5)
  try await dictate("Rewrite this.")
  session.process(.gesture(.connected(2)))
  session.process(.gesture(.link(epoch: 1, ms: 500)), at: 501)
  precondition(proposal != nil)
  session.process(.gesture(.link(epoch: 2, ms: 600)), at: 601)
  try await settle()
  precondition(proposal == nil && editor.text != original && editor.physicalReturns == 1)
  precondition(tones.contains(.start) && tones.contains(.sent) && tones.contains(.cancel))
  let before = tones.count
  session.sounds(false)
  try await dictate("New line.")
  precondition(tones.count == before)
  print("PASS commands, guarded proposals, cancellation, timeout, cues and mute")
}

@MainActor func downloadTests(port: Int) async throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: dir) }
  let target = dir.appendingPathComponent("model")
  let stage = target.appendingPathExtension("partial")
  try fm.createDirectory(at: stage, withIntermediateDirectories: true)
  let partial = stage.appendingPathComponent("fixture")
  try Data("a".utf8).write(to: partial)
  let wrong = ModelDownload(loopbackPort: port, bytes: 3, digest: "wrong")
  do { try await wrong.install(at: target) { _ in }; fatalError() }
  catch CocoaError.fileReadCorruptFile {}
  precondition(!fm.fileExists(atPath: target.path) && !fm.fileExists(atPath: partial.path))
  try Data("a".utf8).write(to: partial)
  let asset = ModelDownload(loopbackPort: port, bytes: 3,
    digest: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  var states = [ModelProgress]()
  try await asset.install(at: target) { states.append($0) }
  let data = try Data(contentsOf: target.appendingPathComponent("fixture"))
  precondition(data == Data("abc".utf8) && states.first == .downloading(received: 1, total: 3))
  precondition(states.suffix(2) == [.verifying,.ready])
  print("PASS loopback range resume, progress, SHA-256 rejection and atomic install")
}
