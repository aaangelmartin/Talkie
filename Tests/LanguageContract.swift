import Contracts
import Foundation
import Language
import Persistence

/// Every change must survive reopening, including multiple corrections for one dictation.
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
    let saved = try History(file).corrections()
    precondition(saved == history)
    print("PASS correction log and vocabulary", got.count)
    guard got == want else {
      print("FAIL Store loses corrections made in the same dictation")
      exit(1)
    }
  }
}
