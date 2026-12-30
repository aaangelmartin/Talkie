/// Fixes by sound what the second transcript missed. It never touches a valid word.
struct Corrector {
  static let threshold = 0.72
  /// Terms with four sounds or fewer collide easily.
  static let short = 0.8
  /// A capital inside a sentence is probably a name.
  static let name = 0.9
  /// Distance to the second best term; closer than this is a guess.
  static let margin = 0.08
  let terms: [Term]
  let learned: Learned

  func apply(to draft: inout Draft) {
    applyRules(to: &draft)
    guard draft.lexicon.ready, !terms.isEmpty else { return }
    let tokens = draft.tokens()
    let english = draft.englishSentences(tokens)
    let single = Dictionary(
      terms.filter { $0.words.count == 1 }.map { ($0.words[0], $0) },
      uniquingKeysWith: { a, _ in a })
    // Validity is asked once per word, not once per window.
    let free = tokens.map { token in
      !token.isLocked && single[token.fold] == nil
        && !draft.lexicon.isGuarded(token.lower, inEnglish: english.contains(token.sentence))
    }
    let longest = min(3, (terms.map(\.words.count).max() ?? 1) + 1)
    var found = [(score: Double, window: Range<Int>, text: String)]()
    for i in tokens.indices {
      for size in 1...longest where i + size <= tokens.count {
        let window = tokens[i..<i + size]
        guard free[i..<i + size].contains(true), draft.isRun(window),
          !window.contains(where: \.isLocked)
        else { continue }
        let words = window.map(\.fold)
        if size == 1, words[0].count < 3 { continue }
        let key = Sound.key(words.joined())
        var best: (Double, Term)?
        var second = 0.0
        for term in terms {
          let score = term.resemblance(key)
          if score > best?.0 ?? 0 {
            second = best?.0 ?? 0
            best = (score, term)
          } else {
            second = max(second, score)
          }
        }
        guard let (score, term) = best, score - second >= Self.margin,
          zip(window, free[i..<i + size]).allSatisfy({ token, isFree in
            // "back end" is two English words, and still exactly how "backend" is spelled.
            (isFree
              && (term.words.count > 1 || words.joined() == term.words[0]
                || !draft.lexicon.isEnglish(token.lower)))
              || (term.words.count > 1 && term.words.contains(token.fold))
          }),
          score == 1 || !Sound.isInflection(words.joined(), term.words.joined()),
          !learned.isBlocked(words, term.text)
        else { continue }
        var need =
          (term.keys.map(\.count).min() ?? 0) <= 4 || key.count <= 4 ? Self.short : Self.threshold
        if window.contains(where: { $0.isCapitalized && !$0.startsSentence }) {
          need = max(need, Self.name)
        }
        if score >= need {
          found.append((score, i..<i + size, term.spelled(asStart: tokens[i].startsSentence)))
        }
      }
    }
    var used = Set<Int>()
    var changes = [(Range<Int>, String)]()
    for (_, window, text) in found.sorted(by: {
      ($0.score, $0.window.count) > ($1.score, $1.window.count)
    })
    where used.isDisjoint(with: window) {
      used.formUnion(window)
      changes.append(
        (
          tokens[window.lowerBound].range
            .lowerBound..<tokens[window.upperBound - 1].range.upperBound, text
        ))
    }
    // Restores the listed capitals: "github" to "GitHub". Ordinary words keep theirs.
    for (i, token) in tokens.enumerated() where !token.shielded && !used.contains(i) {
      guard let term = single[token.fold], term.text != token.text,
        !(token.startsSentence && term.text == term.text.lowercased()),
        !draft.lexicon.isGuarded(token.lower, inEnglish: english.contains(token.sentence))
      else { continue }
      changes.append((token.range, term.text))
    }
    for (range, text) in changes.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
      draft.replace(range, with: text, .term)
    }
  }

  /// Phrases the user corrected twice: "pásale el inter" becomes "pásale el linter".
  private func applyRules(to draft: inout Draft) {
    for rule in learned.rules {
      let tokens = draft.tokens()
      let phrase = rule.context + rule.heard
      guard tokens.count >= phrase.count else { continue }
      for i in (0...tokens.count - phrase.count).reversed() {
        let window = tokens[i..<i + phrase.count]
        guard zip(window, phrase).allSatisfy({ $0.fold == $1 }), draft.isRun(window) else {
          continue
        }
        let target = window.dropFirst(rule.context.count)
        guard !target.contains(where: \.isLocked), let first = target.first, let last = target.last
        else { continue }
        draft.replace(
          first.range.lowerBound..<last.range.upperBound,
          with: Term(rule.text).spelled(asStart: first.startsSentence), .term)
      }
    }
  }
}
