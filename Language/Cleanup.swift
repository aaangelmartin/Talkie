import Contracts

/// Rules that tidy the text without changing what it says. Every change can be undone.
struct Cleanup {
  let symbols: [[String]: String]
  let style: Style

  func apply(to draft: inout Draft) {
    let original = draft
    nameSymbols(&draft)
    dropFillers(&draft)
    dropRepetitions(&draft)
    resolveCorrections(&draft)
    format(&draft)
    if style != .terminal { makeList(&draft) }  // A line break may run a command there.
    tidyPunctuation(&draft)
    if style == .casual || style == .terminal { dropFinalPeriod(&draft) }
    // Never leave a dictation empty: "Eh." was all there was.
    if draft.tokens().isEmpty { draft = original }
  }

  /// Removes a stretch and hands its capital to the word that takes its place.
  private func remove(
    _ range: Range<Int>, _ kind: Edit.Kind, capital: Bool, from draft: inout Draft
  ) {
    if capital, range.upperBound < draft.chars.count, draft.chars[range.upperBound].isLowercase {
      let next = draft.chars[range.upperBound]
      draft.replace(range.lowerBound..<range.upperBound + 1, with: next.uppercased(), kind)
    } else {
      draft.replace(range, with: "", kind)
    }
  }

  // MARK: Fillers

  static let fillers: Set<String> = [
    "eh", "ehh", "ehm", "em", "emm", "mmm", "hmm", "um", "uh", "uhh", "uhm", "erm",
  ]
  private static let binding: Set<String> = [
    "que", "de", "del", "el", "la", "los", "las", "un", "una", "en", "con", "por", "para", "a",
    "al",
    "su", "mi", "tu", "the", "an", "of", "to", "in", "with",
  ]

  private func dropFillers(_ draft: inout Draft) {
    let t = draft.tokens()
    for i in t.indices.reversed() where Self.fillers.contains(t[i].lower) && !t[i].shielded {
      let token = t[i]
      guard token.text == token.lower || token.startsSentence else { continue }
      let before =
        i > 0 ? draft.gap(t[i - 1], token) : String(draft.chars[..<token.range.lowerBound])
      let after =
        i + 1 < t.count
        ? draft.gap(token, t[i + 1]) : String(draft.chars[token.range.upperBound...])
      // "¿eh?" and "¡eh!" mean something, and so does "2 em".
      if (before + after).contains(where: { "¿?¡!()".contains($0) }) { continue }
      if i > 0, t[i - 1].isLocked { continue }
      if ["em", "um"].contains(token.lower), !after.hasPrefix(","), !after.hasPrefix("…") {
        continue
      }
      if i + 1 == t.count {
        // At the end keep the final mark: "vale, eh." becomes "vale."
        if i > 0 {
          let marks = after.hasPrefix("…") || after.hasPrefix("...") ? "" : after
          draft.replace(t[i - 1].range.upperBound..<draft.chars.count, with: marks, .filler)
        }
        continue
      }
      guard after.trimmingPrefix(while: { ",….".contains($0) }) == " " else { continue }
      if i == 0 || token.startsSentence {
        remove(
          token.range.lowerBound..<t[i + 1].range.lowerBound, .filler, capital: token.isCapitalized,
          from: &draft)
      } else if before == " " || before == ", " {
        // One comma stays unless the pause split words that belong together.
        let isBound = Self.binding.contains(t[i - 1].lower) || Self.binding.contains(t[i + 1].lower)
        let glue = before == ", " && !isBound ? ", " : " "
        draft.replace(t[i - 1].range.upperBound..<t[i + 1].range.lowerBound, with: glue, .filler)
      }
    }
    // "Bueno, pues quiero" at the start only buys time.
    let s = draft.tokens()
    let english = draft.englishSentences(s)
    for i in s.indices.reversed()
    where s[i].startsSentence && s[i].lower == "bueno" && !s[i].shielded
      && !english.contains(s[i].sentence)
    {
      guard i + 4 < s.count, s[i + 4].sentence == s[i].sentence, s[i + 1].lower == "pues",
        [" ", ", "].contains(draft.gap(s[i], s[i + 1])),
        [" ", ", "].contains(draft.gap(s[i + 1], s[i + 2])),
        !Words.negations.contains(s[i + 2].lower)
      else { continue }
      remove(
        s[i].range.lowerBound..<s[i + 2].range.lowerBound, .filler, capital: s[i].isCapitalized,
        from: &draft)
    }
  }

  // MARK: Repetitions

  /// Only words nobody doubles on purpose: "muy muy", "no no" or "para para" stay.
  private static let stutters: Set<String> = [
    "el", "los", "las", "un", "de", "del", "en", "que", "con", "por", "al", "su", "tu", "se", "le",
    "the", "an", "of", "to", "with", "and", "i",
  ]
  private static let phraseStarts: Set<String> = stutters.union([
    "la", "una", "a", "para", "si", "cuando", "porque", "quiero", "como", "in", "for", "if", "we",
  ])

  private func dropRepetitions(_ draft: inout Draft) {
    var i = 0
    var t = draft.tokens()
    while i < t.count {
      var hit = false
      for size in [4, 3, 2, 1] where i + 2 * size <= t.count {
        let a = t[i..<i + size]
        let b = t[i + size..<i + 2 * size]
        guard zip(a, b).allSatisfy({ $0.lower == $1.lower }), !(a + b).contains(where: \.isLocked),
          draft.isRun(a), draft.isRun(b),
          [" ", ", ", "... ", "… "].contains(draft.gap(a.last!, b.first!)),
          size == 1 ? Self.stutters.contains(t[i].lower) : Self.phraseStarts.contains(t[i].lower)
        else { continue }
        // Three in a row is a pattern, not a slip: "poco a poco a poco", "la, la, la".
        if i > 0, size > 1, t[i - 1].lower == a.last!.lower { continue }
        remove(
          a.first!.range.lowerBound..<b.first!.range.lowerBound, .repetition,
          capital: a.first!.isCapitalized, from: &draft)
        t = draft.tokens()
        hit = true
        break
      }
      if !hit { i += 1 }
    }
  }

  // MARK: Self-corrections

  private static let markers: [[String]] = [
    ["no", "perdona"], ["no", "perdon"], ["no", "mejor", "dicho"], ["no", "quiero", "decir"],
    ["no", "espera"], ["no", "digo"], ["perdona"], ["perdon"], ["mejor", "dicho"],
    ["quiero", "decir"],
    ["digo"], ["corrijo"],
  ]
  private static let leads: Set<String> = [
    "el", "la", "los", "las", "a", "al", "en", "con", "de", "del", "para", "un", "una",
  ]
  private static let follows: Set<String> = [
    "a", "en", "por", "de", "del", "con", "y", "para", "mejor", "que", "al",
  ]
  private static let hours: Set<String> = Set(
    "una dos tres cuatro cinco seis siete ocho nueve diez once doce".split(separator: " ").map(
      String.init))

  private enum Sort: Equatable { case day, month, hour, name, noun, other }
  private func sort(_ token: Token, after lead: String, _ lexicon: Lexicon) -> Sort {
    if Words.days.contains(token.fold) { return .day }
    if Words.months.contains(token.fold) { return .month }
    if lead == "las" || lead == "la" {
      if Self.hours.contains(token.fold) || Int(token.text).map({ (1...24).contains($0) }) == true {
        return .hour
      }
    }
    if token.isLocked { return .other }
    return token.isCapitalized && !token.startsSentence ? .name : .noun
  }

  /// "el martes, no, perdona, el jueves" keeps "el jueves". Both sides must have the same shape,
  /// and plain amounts are never resolved.
  private func resolveCorrections(_ draft: inout Draft) {
    var i = 1
    var t = draft.tokens()
    var english = draft.englishSentences(t)
    while i < t.count {
      defer { i += 1 }
      guard !english.contains(t[i].sentence),
        let marker = Self.markers.first(where: { m in
          i + m.count < t.count
            && zip(t[i..<i + m.count], m).allSatisfy { $0.fold == $1 && !$0.shielded }
        })
      else { continue }
      let opens = draft.gap(t[i - 1], t[i])
      let r = i + marker.count
      guard opens == ", " || (opens == ". " && marker.count > 1), draft.gap(t[r - 1], t[r]) == ", ",
        zip(t[i..<r], t[i + 1..<r]).allSatisfy({ [" ", ", "].contains(draft.gap($0, $1)) })
      else { continue }
      // The repair: one or two small words and the content.
      var c = r
      while c < t.count, c - r < 2, Self.leads.contains(t[c].lower) { c += 1 }
      let size = c - r + 1
      guard c > r, c < t.count, i >= size, draft.isRun(t[r...c]) else { continue }
      let start = i - size
      let old = t[start..<i]
      guard draft.isRun(old), zip(old.dropLast(), t[r..<c]).allSatisfy({ $0.lower == $1.lower })
      else { continue }
      let lead = t[c - 1].lower
      let kind = sort(t[i - 1], after: lead, draft.lexicon)
      guard kind != .other, kind == sort(t[c], after: lead, draft.lexicon),
        t[i - 1].fold != t[c].fold
      else { continue }
      // A new sentence that only starts the same way must survive.
      if c + 1 < t.count, draft.isAdjacent(t[c], t[c + 1]), !Self.follows.contains(t[c + 1].lower) {
        continue
      }
      if kind == .noun || kind == .name {
        guard opens == ", ", c + 1 == t.count || !draft.isAdjacent(t[c], t[c + 1]) else { continue }
      }
      // With "no es el martes" it is unclear which day is being denied.
      if t[..<start].contains(where: {
        $0.sentence == t[i - 1].sentence && Words.negations.contains($0.lower)
      }) {
        continue
      }
      remove(
        t[start].range.lowerBound..<t[r].range.lowerBound, .correction,
        capital: t[start].isCapitalized, from: &draft)
      t = draft.tokens()
      english = draft.englishSentences(t)
      i = start
    }
  }

  // MARK: Times, dates and units

  private static let units = [
    "milisegundos": "ms", "megabytes": "MB", "gigabytes": "GB", "kilobytes": "KB",
  ]

  private func format(_ draft: inout Draft) {
    let t = draft.tokens()
    let english = draft.englishSentences(t)
    let quotes = Set<Character>("\"«“`")
    if draft.chars.contains(where: quotes.contains) { return }
    for i in t.indices.reversed() where !english.contains(t[i].sentence) {
      func word(_ j: Int) -> String { t.indices.contains(j) ? t[j].lower : "" }
      func isRun(_ n: Int) -> Bool { i + n < t.count && draft.isRun(t[i...i + n]) }
      let isFigure = t[i].text.allSatisfy { $0.isNumber || $0 == "." || $0 == "," }
      if isFigure, isRun(2), i >= 2, ["la", "las"].contains(word(i - 1)),
        ["a", "de", "desde", "hasta", "sobre", "para"].contains(word(i - 2)),
        let hour = Int(t[i].text), (1...12).contains(hour), word(i + 1) == "y",
        let minutes = ["media": "30", "cuarto": "15"][word(i + 2)],
        // "a las 4 y media docena" is not half past four.
        !isRun(3) || Self.follows.contains(word(i + 3))
      {
        draft.replace(
          t[i].range.upperBound..<t[i + 2].range.upperBound, with: ":" + minutes, .format)
      } else if isFigure, isRun(2), word(i + 1) == "por", word(i + 2) == "ciento" {
        draft.replace(t[i + 1].range.lowerBound..<t[i + 2].range.upperBound, with: "%", .format)
      } else if isFigure, isRun(1), let unit = Self.units[word(i + 1)] {
        draft.replace(t[i + 1].range, with: unit, .format)
      } else if Words.months.contains(t[i].fold), isRun(2), word(i + 1) == "de" {
        // The recognizer writes years as amounts: "enero de 2.027".
        let year = t[i + 2].text
        let digits = year.filter(\.isNumber)
        if year.count == 5, digits.count == 4, year.dropFirst().first == ".",
          let value = Int(digits), (1900...2099).contains(value)
        {
          draft.replace(t[i + 2].range, with: digits, .format)
        }
      }
      if let day = Words.dayNumbers[t[i].fold], t[i].text == t[i].lower, isRun(2), i > 0,
        word(i - 1) == "el", word(i + 1) == "de", Words.months.contains(t[i + 2].fold),
        !t[i + 2].isCapitalized, day != 2 || t[i + 2].fold != "mayo"  // A holiday, not a date.
      {
        draft.replace(t[i].range, with: String(day), .format)
      }
    }
  }

  // MARK: Lists

  private static let ordinals = [
    ["primero", "segundo", "tercero", "cuarto", "quinto", "sexto", "septimo", "octavo"],
    ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"],
  ]
  private static let articles: Set<String> = [
    "el", "la", "lo", "un", "al", "del", "mi", "su", "the", "a", "my", "at",
  ]

  private func makeList(_ draft: inout Draft) {
    let t = draft.tokens()
    for names in Self.ordinals {
      guard
        let first = t.indices.first(where: { opensItem($0, t, draft) && t[$0].fold == names[0] })
      else { continue }
      var marks = [first]
      for name in names.dropFirst() {
        guard
          let next = t.indices.first(where: {
            $0 > marks.last! + 1 && t[$0].fold == name && opensItem($0, t, draft)
          })
        else { break }
        marks.append(next)
      }
      let isAnnounced = first > 0 && draft.gap(t[first - 1], t[first]).contains(":")
      guard marks.count >= (isAnnounced ? 2 : 3) else { continue }
      let last = t.lastIndex { $0.sentence == t[marks.last!].sentence }!
      var items = [String]()
      for (n, mark) in marks.enumerated() {
        var end = n + 1 < marks.count ? marks[n + 1] - 1 : last
        if n + 1 < marks.count, ["y", "and", "e"].contains(t[end].lower) { end -= 1 }
        guard end > mark, end - mark <= 25, t[mark + 1].sentence == t[end].sentence,
          t[mark].sentence == t[mark + 1].sentence,
          !["de", "of", "que"].contains(t[mark + 1].lower)
        else { return }
        let body = String(draft.chars[t[mark + 1].range.lowerBound..<t[end].range.upperBound])
        items.append("\(n + 1). " + body.prefix(1).uppercased() + body.dropFirst())
      }
      var low = t[first].range.lowerBound
      var high = t[last].range.upperBound
      let tail = last + 1 < t.count ? draft.gap(t[last], t[last + 1]) : String(draft.chars[high...])
      // Questions and quotes would lose their closing mark.
      guard tail.allSatisfy({ $0 == "." || $0 == " " }) else { return }
      high += tail.count
      if first > 0, draft.gap(t[first - 1], t[first]).last != " " { return }
      if first > 0 {
        low = t[first - 1].range.upperBound + draft.gap(t[first - 1], t[first]).count - 1
      }
      draft.replace(
        low..<high,
        with: (first > 0 ? "\n" : "") + items.joined(separator: "\n")
          + (last + 1 < t.count ? "\n" : ""), .list)
      return
    }
  }
  private func opensItem(_ i: Int, _ t: [Token], _ draft: Draft) -> Bool {
    if t[i].shielded { return false }
    guard i > 0, !t[i].startsSentence else { return true }
    if Self.articles.contains(t[i - 1].lower) { return false }
    return draft.gap(t[i - 1], t[i]).contains { ",:;".contains($0) }
      || ["y", "and", "e"].contains(t[i - 1].lower)
  }

  // MARK: Code names

  /// Known compound names by their parts. Two names that sound the same cancel out.
  static func symbols(words: [String], context: Context) -> [[String]: String] {
    var out = [[String]: String]()
    var clashes = Set<[String]>()
    let visible = (context.selection.suffix(4000) + " " + context.nearby.suffix(4000))
      .split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init)
    for name in words + context.project.prefix(2000) + visible where name.count <= 60 {
      let isCompound =
        name.contains("_")
        || name.dropFirst().contains(where: \.isUppercase)
          && name.contains(where: \.isLowercase)
      guard isCompound, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else {
        continue
      }
      let parts = Sound.pieces(name)
      guard (2...6).contains(parts.count) else { continue }
      if let old = out[parts], old != name { clashes.insert(parts) }
      out[parts] = name
    }
    return out.filter { !clashes.contains($0.key) }
  }
  private static let introducers: Set<String> = [
    "funcion", "metodo", "variable", "clase", "constante", "componente", "hook", "propiedad",
    "campo",
    "parametro", "tipo", "function", "method", "class", "constant", "component", "property",
    "field",
    "parameter", "type", "call", "rename", "renombra", "llama",
  ]

  private static let connectors: Set<String> = ["a", "to", "por", "y", "and"]

  private func nameSymbols(_ draft: inout Draft) {
    guard !symbols.isEmpty else { return }
    let joined = Dictionary(
      symbols.map { ($0.key.joined(), $0.value) }, uniquingKeysWith: { a, _ in a })
    let names = Set(symbols.values)
    var t = draft.tokens()
    // "la función X", "X y", "renombra X a Y": what comes next is another name.
    func isIntroduced(_ i: Int) -> Bool {
      guard i > 0 else { return false }
      return Self.introducers.contains(t[i - 1].fold) || names.contains(t[i - 1].text)
        || i > 1 && names.contains(t[i - 2].text) && Self.connectors.contains(t[i - 1].lower)
    }
    var i = 0
    while i < t.count {
      defer { i += 1 }
      let hasCapitals = t[i].text.dropFirst().contains(where: \.isUppercase)
      if let name = joined[t[i].fold], name != t[i].text, !t[i].shielded || hasCapitals,
        hasCapitals || isIntroduced(i)
      {
        draft.replace(t[i].range, with: name, .symbol)
        t = draft.tokens()
        continue
      }
      for size in stride(from: min(6, t.count - i), to: 1, by: -1) {
        let window = t[i..<i + size]
        guard let name = symbols[window.map(\.fold)], draft.isRun(window),
          !window.contains(where: \.shielded)
        else { continue }
        let isOrdinary =
          window.allSatisfy { draft.lexicon.isSpanish($0.lower) }
          || draft.englishSentences(t).contains(t[i].sentence)
        guard isIntroduced(i) || (size >= 3 && !isOrdinary) else { continue }
        draft.replace(
          window.first!.range.lowerBound..<window.last!.range.upperBound, with: name, .symbol)
        t = draft.tokens()
        break
      }
    }
  }

  // MARK: Punctuation

  private func tidyPunctuation(_ draft: inout Draft) {
    if draft.chars.contains(where: { "`\"«“".contains($0) }) { return }
    var i = draft.chars.count - 1
    while i > 0 {
      let a = draft.chars[i - 1]
      let b = draft.chars[i]
      if a == " ", b == " " || b == "," || b == ";" || (b == "." && !isDotted(i, draft)) {
        draft.replace(i - 1..<i, with: "", .punctuation)
      } else if a == ",", b == "," {
        draft.replace(i - 1..<i, with: "", .punctuation)
      }
      i = min(i, draft.chars.count) - 1
    }
  }
  /// " .env" and " ..." start something; " ." only ends it.
  private func isDotted(_ i: Int, _ draft: Draft) -> Bool {
    i + 1 < draft.chars.count && !draft.chars[i + 1].isWhitespace
  }

  private func dropFinalPeriod(_ draft: inout Draft) {
    guard let last = draft.chars.last, last == ".", draft.chars.dropLast().last != ".",
      !draft.chars.dropLast().contains(where: { "\n?!".contains($0) }),
      Set(draft.tokens().map(\.sentence)).count == 1
    else { return }
    draft.replace(draft.chars.count - 1..<draft.chars.count, with: "", .style)
  }
}

extension String {
  fileprivate func trimmingPrefix(while drop: (Character) -> Bool) -> String {
    String(self.drop(while: drop))
  }
}
