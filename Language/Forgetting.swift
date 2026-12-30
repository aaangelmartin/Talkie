import Contracts
import Foundation

extension Learned {
  /// The corrections that taught a word, oldest first. Their ids are those of the dictations.
  public static func lessons(_ word: String, in history: [Correction]) -> [Correction] {
    history.filter { item in
      guard !item.undo else { return false }
      let votes = [UUID(), UUID()].map { Correction($0, item.before, item.after) }
      return Learned(votes).words == [word]
    }
  }
  /// Undo entries that outvote every correction that taught `word`. The log itself is append-only.
  public static func forgetting(_ word: String, in history: [Correction]) -> [Correction] {
    guard Learned(history).words.contains(word) else { return [] }
    let lessons = lessons(word, in: history)
    var undos = [Correction]()
    while Learned(history + undos).words.contains(word), undos.count < lessons.count {
      let lesson = lessons[undos.count]
      undos.append(Correction(lesson.id, lesson.before, lesson.after, undo: true))
    }
    return undos
  }
}
