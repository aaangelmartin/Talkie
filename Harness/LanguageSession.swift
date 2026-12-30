import Contracts
import Foundation
import Language
import Session

/// No hardware, real editors or user database. Speech can be simulated or served by XPC.
@MainActor public func languageSession(
  speech: any Speech, store: any Store, file: URL, samples: Int, snippets: [String: String] = [:]
) async throws -> Entry {
  var preferences = Preferences()
  preferences.snippets = snippets
  let mic = Microphone()
  mic.file = file
  mic.samples = samples
  let editor = Editor()
  editor.field = Field(42, UUID(), "test.editor")
  let session = DictationSession(preferences, recorder: mic, speech: speech, target: editor,
    engine: Engine(learned: Learned(try store.corrections())), store: store)
  session.process(.gesture(.toggle))
  session.process(.gesture(.toggle))
  let deadline = ContinuousClock.now + .seconds(90)
  while editor.text.isEmpty && ContinuousClock.now < deadline {
    try await Task.sleep(for: .milliseconds(10))
  }
  guard let entry = try store.history().first, !editor.text.isEmpty, editor.text == entry.text,
    Revision(text: entry.text, edits: entry.edits).original == entry.original.plain
  else { throw CocoaError(.coderInvalidValue) }
  print("PASS language session, reversible history and simulated paste")
  return entry
}
