import Contracts

/// Picks the words worth listening for: at most 30, and only those with a reason to be there.
struct Selection {
  static let limit = 30
  let lexicon: Lexicon
  var budget = Duration.milliseconds(3)

  private static let technical = [
    "README", "merge", "refactor", "commit", "rebase", "linter",
  ]

  func words(_ context: Context, vocabulary: [String], app: String) -> [String] {
    let clock = ContinuousClock()
    let deadline = clock.now + budget * 0.6
    var chosen = [String: (text: String, points: Int, order: Int)]()
    func add(_ items: [String], points: Int, most: Int) {
      var seen = Set<String>()
      for item in items where seen.count < most {
        let id = fold(item)
        guard seen.insert(id).inserted else { continue }
        if let old = chosen[id] {
          chosen[id] = (old.text, old.points + points, old.order)
        } else {
          chosen[id] = (item, points, chosen.count)
        }
      }
    }
    // Closest first: the end of the nearby text is where the cursor usually is.
    let near =
      candidates(context.selection.prefix(4000), until: deadline)
      + candidates(context.nearby.suffix(4000), until: deadline).reversed()
    add(near, points: 5, most: 10)
    let vocabulary = vocabulary.prefix(500).filter { !$0.isEmpty && $0.count <= 60 }
    add(Array(vocabulary), points: 4, most: 12)
    let window =
      clock.now < deadline ? candidates(context.window.prefix(8000), until: deadline) : []
    add(window, points: 2, most: 6)
    if clock.now < deadline {
      // Project names only when something on screen mentions part of them.
      let visible = Set((near + window).flatMap(Sound.pieces).filter { $0.count >= 4 })
      var related = [String]()
      for name in context.project.prefix(2000) where related.count < 6 {
        if clock.now >= deadline { break }
        if isTechnical(name), Sound.pieces(name).contains(where: visible.contains) {
          related.append(name)
        }
      }
      add(related, points: 2, most: 6)
    }
    if Apps.isCoding(app) { add(Self.technical, points: 1, most: 6) }
    return chosen.values.sorted { ($1.points, $0.order) < ($0.points, $1.order) }
      .prefix(Self.limit).map(\.text)
  }

  private func candidates(_ text: Substring, until deadline: ContinuousClock.Instant) -> [String] {
    var out = [String]()
    var starts = true
    let clock = ContinuousClock()
    for (i, chunk) in text.split(whereSeparator: \.isWhitespace).enumerated() {
      if i % 32 == 31, clock.now >= deadline { break }
      let word = chunk.trimming { !($0.isLetter || $0.isNumber) }
      defer { starts = chunk.last.map { ".?!:".contains($0) } ?? true }
      guard isTechnical(String(word)) else { continue }
      let hasShape = word.dropFirst().contains { $0.isUppercase || $0 == "_" || $0 == "." }
      if hasShape
        || (word.first!.isUppercase && !starts
          && !lexicon.isGuarded(String(word), inEnglish: false))
      {
        out.append(String(word))
      }
    }
    return out
  }

  /// Leaves out addresses, links and anything that could be a key or a password.
  private func isTechnical(_ word: String) -> Bool {
    guard (3...32).contains(word.count), word.contains(where: \.isLetter) else { return false }
    if word.contains(where: { "@/\\=:+$~%&".contains($0) }) { return false }
    let digits = word.count(where: \.isNumber)
    return digits * 4 <= word.count && !(digits > 0 && word.count >= 16)
  }
}

extension Substring {
  func trimming(_ drop: (Character) -> Bool) -> Substring {
    var s = self
    while let c = s.first, drop(c) { s.removeFirst() }
    while let c = s.last, drop(c) { s.removeLast() }
    return s
  }
}
