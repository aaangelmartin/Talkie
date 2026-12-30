import Contracts
import Foundation
import Language
import Persistence

/// Fails today, on purpose: run it with `Checks language-contract`.
/// `Store.learn` keeps one correction per dictation, so the learning policy loses votes.
@MainActor enum LanguageContract {
  static func run() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let ids = (0..<4).map { _ in UUID() }
    let history =
      ids.flatMap { [Correction($0, "ritmi", "README"), Correction($0, "comis", "commit")] }
      + [Correction(ids[0], "ritmi", "README", undo: true)]
    let store = try History(file)
    for item in history { try store.learn(item) }
    // Four votes minus two leaves README in, and commit was never undone.
    let want = Learned(history).words.sorted()
    let got = try store.vocabulary()
    print("want \(want)\ngot  \(got)")
    guard got == want else {
      print("FAIL Store loses corrections made in the same dictation")
      exit(1)
    }
  }
}
