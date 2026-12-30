import Contracts
import Foundation

/// What the user's corrections add up to. Rebuild it from the full history after each one.
public struct Learned: Sendable, Equatable {
  public struct Rule: Sendable, Equatable, Hashable {
    /// Words before the mistake that must also match. Needed when the mistake is a valid word.
    public let context: [String]
    public let heard: [String]
    public let text: String
  }
  struct Pair: Sendable, Hashable {
    let heard: [String]
    let text: String
  }
  public private(set) var words = [String]()
  public private(set) var rules = [Rule]()
  var blocked = Set<Pair>()

  public init() {}

  /// Corrections in the order they happened. Two votes from different dictations add a word.
  /// An undo subtracts two and blocks that pair for good.
  public init(_ history: [Correction], lexicon: Lexicon = .system) {
    var votes = [String: Set<UUID>]()
    var ruleVotes = [Rule: Set<UUID>]()
    var undos = [String: Int]()
    var order = [String]()
    let changes = history.compactMap { item in
      Self.change(item, lexicon).map { (item, $0) }
    }
    for (item, change) in changes where item.undo {
      blocked.insert(Pair(heard: change.heard, text: fold(change.text)))
      undos[change.text, default: 0] += 1
    }
    for (item, change) in changes where !item.undo {
      // A blocked pair still counts what it had voted; the undo outweighs it.
      if votes[change.text] == nil { order.append(change.text) }
      votes[change.text, default: []].insert(item.id)
      if !isBlocked(change.heard, change.text) { ruleVotes[change, default: []].insert(item.id) }
    }
    words = order.reversed().filter { votes[$0]!.count - 2 * undos[$0, default: 0] >= 2 }
    rules = ruleVotes.filter { rule, ids in
      ids.count >= 2 && words.contains(rule.text)
        && (!rule.context.isEmpty
          || !rule.heard.contains { lexicon.isGuarded($0, inEnglish: false) })
    }.keys.sorted {
      ($0.context + $0.heard).joined(separator: " ")
        < ($1.context + $1.heard).joined(separator: " ")
    }
  }

  func isBlocked(_ heard: [String], _ text: String) -> Bool {
    !blocked.isEmpty && blocked.contains(Pair(heard: heard, text: fold(text)))
  }

  /// The one stretch that changed, or nil if this is not a correction of a misheard word.
  private static func change(_ item: Correction, _ lexicon: Lexicon) -> Rule? {
    let old = Draft(item.before, lexicon: lexicon).tokens()
    let new = Draft(item.after, lexicon: lexicon).tokens()
    var start = 0
    while start < old.count, start < new.count, old[start].text == new[start].text { start += 1 }
    var a = old.count
    var b = new.count
    while a > start, b > start, old[a - 1].text == new[b - 1].text {
      a -= 1
      b -= 1
    }
    let heard = old[start..<a]
    let fixed = new[start..<b]
    guard (1...3).contains(heard.count), (1...3).contains(fixed.count),
      !heard.contains(where: \.isLocked),
      !fixed.contains(where: {
        Words.negations.contains($0.lower) || Words.numbers.contains($0.lower)
      })
    else { return nil }
    let text = fixed.map(\.text).joined(separator: " ")
    let from = heard.map(\.fold)
    let to = fixed.map(\.fold)
    let term = Term(text)
    if from == to {
      // Accents and first capitals are not vocabulary; "github" to "GitHub" is.
      guard text.dropFirst().contains(where: \.isUppercase) else { return nil }
    } else {
      guard !Sound.isInflection(from.joined(), to.joined()),
        term.resemblance(Sound.key(from.joined())) >= 0.5
      else { return nil }
    }
    // An ordinary lowercase word would only distract the recognizer.
    if text == text.lowercased(), fixed.allSatisfy({ lexicon.isSpanish($0.lower) }) { return nil }
    let isValid = heard.contains { lexicon.isGuarded($0.lower, inEnglish: false) }
    let context = isValid ? old[max(0, start - 2)..<start].map(\.fold) : []
    return Rule(context: context, heard: from, text: text)
  }
}
