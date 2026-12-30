import Contracts
import Foundation
import Harness
import Session

@MainActor func sessionTests() async throws {
  let remote = Controls()
  let mic = Microphone()
  let voice = Voice()
  let editor = Editor()
  let store = Memory()
  let field = Field(42, UUID(), "test.editor")
  editor.field = field
  var prefs = Preferences()
  precondition(prefs.autoSend.isEmpty && !prefs.dji)
  prefs.microphone = "test.input"
  prefs.electron = ["test.editor"]
  prefs.excluded = ["private"]
  prefs.autoSend = ["test.editor"]
  let session = DictationSession(
    prefs, recorder: mic, speech: voice, target: editor, engine: Words(), store: store)
  precondition(
    editor.electron == prefs.electron && editor.excluded == prefs.excluded
      && mic.microphoneUID == prefs.microphone)
  var cues = 0
  var retries = 0
  var connected = false
  session.cue = {
    precondition(mic.ready)
    cues += 1
  }
  session.status = { if $0 == "retry" { retries += 1 } }
  remote.onConnection = { connected = $0 }
  remote.enabled = true
  remote.connected = true
  precondition(connected)
  remote.start { session.process(.gesture($0)) }
  editor.willPaste = { precondition(store.history().first?.text == "plain") }
  mic.samples = 20 * API.sampleRate
  await voice.crashNext()
  remote.fire(.toggle)
  remote.fire(.send)
  let deadline = ContinuousClock.now + .seconds(5)
  while editor.text != "plain\n" && ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(1)) }
  let attempts = await voice.attempts
  let prefixes = await voice.prefixes
  precondition(cues == 1 && retries == 1 && editor.text == "plain\n")
  precondition(
    attempts.count == 2 && attempts[0] == attempts[1] && prefixes == [attempts[0]]
      && store.history().count == 1)
  editor.willPaste = nil
  editor.selectionRange = NSRange(location: 0, length: 5)
  await rewriteContract(editor, field)
  precondition(editor.text == "dog\n")
  try await speechWireContract(voice, audio: attempts[0], model: attempts[0].file)
  let old = try JSONDecoder().decode(
    Request.self, from: Data(#"{"version":1,"words":[],"idleSeconds":60}"#.utf8))
  precondition(old.final && old.cancelID == nil)
  remote.fire(.toggle)
  session.process(.sleep)
  while !session.active.isEmpty && ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(1)) }
  precondition(store.history().first?.audio.incomplete == true && editor.text == "dog\n")
  print("PASS v1.2 session: prefix, crash retry, durable save before paste, verified send, sleep")
}
