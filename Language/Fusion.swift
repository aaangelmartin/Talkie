/// The plain transcript rules. The biased one may only lend a listed word that sounds like what
/// was heard, and only that word is replaced.
struct Fusion {
  /// One heard word against one listed word, with the second transcript as evidence.
  static let single = 0.7
  /// Several heard words that were really one ("su pabes" for Supabase).
  static let joined = 0.72
  let terms: [Term]
  let learned: Learned

  private struct Change {
    let range: Range<Int>
    let text: String
  }

  func apply(_ biased: String, to draft: inout Draft) {
    guard !terms.isEmpty else { return }
    let a = draft.tokens()
    let other = Draft(biased, lexicon: draft.lexicon)
    let b = other.tokens()
    guard !a.isEmpty, !b.isEmpty, a.count * b.count <= 250_000 else { return }
    let english = draft.englishSentences(a)
    let listed = Set(terms.filter { $0.words.count == 1 }.map { $0.words[0] })
    var changes = [Change]()
    var used = Set<Int>()
    for (left, right) in blocks(a.map(\.fold), b.map(\.fold)) where !left.isEmpty && !right.isEmpty
    {
      for term in terms {
        let size = term.words.count
        for p in max(0, right.lowerBound - size + 1)..<right.upperBound where p + size <= b.count {
          let q = p + size
          guard q > right.lowerBound, zip(b[p..<q], term.words).allSatisfy({ $0.fold == $1 }),
            other.isRun(b[p..<q])
          else { continue }
          if let change = match(
            term, a, b, left, right, p..<q, english: english, listed: listed, draft: draft),
            used.isDisjoint(with: change.0)
          {
            used.formUnion(change.0)
            changes.append(change.1)
          }
        }
      }
    }
    for change in changes.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
      draft.replace(change.range, with: change.text, .fusion)
    }
  }

  private func match(
    _ term: Term, _ a: [Token], _ b: [Token], _ left: Range<Int>, _ right: Range<Int>,
    _ found: Range<Int>, english: Set<Int>, listed: Set<String>, draft: Draft
  ) -> (Range<Int>, Change)? {
    let before = max(0, right.lowerBound - found.lowerBound)
    let after = max(0, found.upperBound - right.upperBound)
    let lows = before > 0 ? left.lowerBound - before..<left.lowerBound - before + 1 : left
    // First, so that a glued neighbour is never swallowed.
    if let split = unglue(term, a, b, left, found, right, english, draft) { return split }
    var best: (score: Double, window: Range<Int>)?
    for low in lows where low >= 0 {
      let highs =
        after > 0
        ? left.upperBound + after...left.upperBound + after
        : low + 1...max(low + 1, left.upperBound)
      for high in highs where high <= a.count && high > low && high - low <= term.words.count + 2 {
        let window = a[low..<high]
        // Words shared by both transcripts must be the same words of the term.
        guard zip(window.prefix(before), term.words).allSatisfy({ $0.fold == $1 }),
          zip(window.suffix(after), term.words.suffix(after)).allSatisfy({ $0.fold == $1 }),
          draft.isRun(window), !window.contains(where: \.isLocked)
        else { continue }
        let isJoined = window.count > term.words.count
        if isJoined, low..<high != left || found != right { continue }
        let changed = a[max(low, left.lowerBound)..<min(high, left.upperBound)]
        guard changed.contains(where: { !isGuarded($0, english, draft) }),
          isJoined || !changed.contains(where: { isGuarded($0, english, draft) }),
          !changed.contains(where: { listed.contains($0.fold) })
        else { continue }
        let heard = window.map(\.fold).joined()
        guard !learned.isBlocked(window.map(\.fold), term.text) else { continue }
        let score = term.resemblance(Sound.key(heard))
        // A form of the term is right as it is, unless it is exactly how the term sounds.
        if score < 1, changed.contains(where: { Sound.isInflection($0.fold, term.words.joined()) })
        {
          continue
        }
        if score >= (isJoined ? Self.joined : Self.single), score > best?.score ?? 0 {
          best = (score, low..<high)
        }
      }
    }
    guard let best else { return nil }
    let range =
      a[best.window.lowerBound].range.lowerBound..<a[best.window.upperBound - 1].range.upperBound
    return (
      best.window,
      Change(range: range, text: term.spelled(asStart: a[best.window.lowerBound].startsSentence))
    )
  }

  /// "Hazmerch" against "Haz merge": the first word stays with the letters that were heard.
  private func unglue(
    _ term: Term, _ a: [Token], _ b: [Token], _ left: Range<Int>, _ found: Range<Int>,
    _ right: Range<Int>, _ english: Set<Int>, _ draft: Draft
  ) -> (Range<Int>, Change)? {
    guard found.lowerBound > right.lowerBound else { return nil }
    let neighbour = b[found.lowerBound - 1].fold
    guard neighbour.count >= 2, draft.lexicon.isSpanish(neighbour) else { return nil }
    for i in left where a[i].fold.hasPrefix(neighbour) && a[i].fold.count >= neighbour.count + 3 {
      let token = a[i]
      guard !token.isLocked, !isGuarded(token, english, draft),
        token.fold.count == token.range.count
      else { continue }
      let rest = String(token.fold.dropFirst(neighbour.count))
      if term.resemblance(Sound.key(rest)) >= Self.joined, !learned.isBlocked([rest], term.text) {
        let range = token.range.lowerBound + neighbour.count..<token.range.upperBound
        return (i..<i + 1, Change(range: range, text: " " + term.text))
      }
    }
    return nil
  }

  private func isGuarded(_ token: Token, _ english: Set<Int>, _ draft: Draft) -> Bool {
    draft.lexicon.isGuarded(token.lower, inEnglish: english.contains(token.sentence))
  }

  /// Differing stretches between two word lists, from their longest common subsequence.
  private func blocks(_ a: [String], _ b: [String]) -> [(Range<Int>, Range<Int>)] {
    let width = b.count + 1
    var table = [Int32](repeating: 0, count: (a.count + 1) * width)
    for i in a.indices.reversed() {
      for j in b.indices.reversed() {
        table[i * width + j] =
          a[i] == b[j]
          ? table[(i + 1) * width + j + 1] + 1
          : max(table[(i + 1) * width + j], table[i * width + j + 1])
      }
    }
    var out = [(Range<Int>, Range<Int>)]()
    var (i, j, x, y) = (0, 0, 0, 0)
    while i < a.count, j < b.count {
      if a[i] == b[j] {
        if x < i || y < j { out.append((x..<i, y..<j)) }
        i += 1
        j += 1
        (x, y) = (i, j)
      } else if table[(i + 1) * width + j] >= table[i * width + j + 1] {
        i += 1
      } else {
        j += 1
      }
    }
    if x < a.count || y < b.count { out.append((x..<a.count, y..<b.count)) }
    return out
  }
}

extension Term {
  func spelled(asStart: Bool) -> String {
    asStart && text == text.lowercased() ? text.prefix(1).uppercased() + text.dropFirst() : text
  }
}
