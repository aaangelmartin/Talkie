import Contracts

/// Turns spoken structure into lines: layout commands, lists and paragraphs.
/// A wrong list is worse than a missed one, so every rule needs more than one sign.
struct Layout {
  func apply(to draft: inout Draft) {
    breakLines(&draft)
    makeLists(&draft)
    splitParagraphs(&draft)
  }

  // MARK: Shared pieces

  private static func phrases(_ text: String) -> [[String]] {
    text.split(separator: "|").map { $0.split(separator: " ").map(String.init) }
  }
  private static func set(_ text: String) -> Set<String> {
    Set(text.split(separator: " ").map(String.init))
  }
  private static let joiners: Set<String> = ["y", "e", "and"]

  private func says(_ phrase: [String], at i: Int, _ t: [Token], _ draft: Draft) -> Bool {
    let end = i + phrase.count
    return end <= t.count && draft.isRun(t[i..<end])
      && zip(t[i..<end], phrase).allSatisfy {
        // Figures are shielded, and here they only mark the place: "1, arregla el login".
        $0.fold == $1 && (!$0.shielded || $1.allSatisfy(\.isNumber))
      }
  }
  /// Capital for the first word of a line, unless it is code, a command or a name like "iPhone".
  private func capital(_ token: Token, _ draft: Draft) -> String {
    let first = String(draft.chars[token.range.lowerBound])
    return token.shielded || Words.commandLine.contains(token.lower) ? first : first.uppercased()
  }

  // MARK: Layout commands

  private static let commands =
    phrases("nueva linea|salto de linea|new line|newline").map { ($0, false) }
    + phrases("punto y aparte|nuevo parrafo|new paragraph").map { ($0, true) }
  /// Said before the words, these talk about them instead of using them.
  private static let mentions = set(
    """
    boton botones opcion opciones tecla teclas atajo comando comandos orden palabra palabras frase \
    digo dice decir dices diga di dicho llama llamado menu pon poner pone añade añadir agrega \
    inserta usa usar quita borra falta faltan button buttons option options key keys shortcut \
    command commands word words phrase say says said called add insert use remove missing press
    """)

  private func breakLines(_ draft: inout Draft) {
    let t = draft.tokens()
    func command(_ i: Int) -> (size: Int, isParagraph: Bool)? {
      Self.commands.first { says($0.0, at: i, t, draft) }.map { ($0.0.count, $0.1) }
    }
    /// Words between a place and the nearest punctuation.
    func reach(_ i: Int, _ step: Int) -> Int {
      var k = i
      while t.indices.contains(k + step), draft.isRun(t[min(k, k + step)...max(k, k + step)]) {
        k += step
      }
      return abs(k - i) + 1
    }
    var found = [(range: Range<Int>, text: String)]()
    var i = 1
    while i < t.count {
      guard var (size, isParagraph) = command(i) else {
        i += 1
        continue
      }
      let start = i
      while let next = command(start + size) {
        size += next.size
        isParagraph = true  // Two in a row leave an empty line.
      }
      let end = start + size
      i = end
      guard end < t.count else { break }
      let before = draft.gap(t[start - 1], t[start])
      let after = draft.gap(t[end - 1], t[end])
      let marks = after.prefix { !$0.isWhitespace }
      guard before.last == " ", let mark = before.first, ",;:.?!…".contains(mark),
        !marks.isEmpty, marks.allSatisfy({ ",;:.".contains($0) }), after.contains(" "),
        !t[..<start].reversed().prefix(while: { $0.sentence == t[start].sentence })
          .contains(where: { Self.mentions.contains($0.fold) })
      else { continue }
      // Between commas it could be one more thing in a series: "negrita, nueva línea, cursiva".
      let isClosed = ".?!…".contains(mark)
      if !isClosed || marks != "." {
        guard isClosed || reach(start - 1, -1) >= 2, reach(end, 1) >= 3,
          !["nuevo", "nueva", "nuevos", "nuevas", "new"].contains(t[end].fold)
        else { continue }
      }
      var close = String(before.dropLast())
      if ",;".contains(mark) { close = isParagraph ? "." : "" }
      var high = t[end - 1].range.upperBound + marks.count + 1
      var line = close + (isParagraph ? "\n\n" : "\n")
      let first = capital(t[end], draft)
      if high == t[end].range.lowerBound, first != String(draft.chars[high]) {
        line += first
        high += 1
      }
      found.append((t[start - 1].range.upperBound..<high, line))
    }
    for change in found.reversed() { draft.replace(change.range, with: change.text, .format) }
  }

  // MARK: Lists

  private struct Marker {
    let words: Range<Int>
    /// Its place in the list. Zero is "por último", which closes any list.
    let number: Int
  }
  private enum Look { case numbers, letters, bullets, options }
  private struct Family {
    let look: Look
    /// The ways of saying each number.
    let steps: [[Phrase]]
  }
  private struct Phrase {
    /// "always" needs a pause after the words. "unannounced" does without it after "tres cosas:".
    enum Pause { case never, unannounced, always }
    let words: [String]
    let pause: Pause
    init(_ text: String) {
      pause = text.hasSuffix(",") ? .always : text.hasSuffix("?") ? .unannounced : .never
      words = text.filter { $0 != "," && $0 != "?" }.split(separator: " ").map(String.init)
    }
  }
  private static let families: [Family] = {
    func list(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    func family(_ look: Look, _ steps: [[String]]) -> Family {
      Family(look: look, steps: steps.map { $0.map(Phrase.init) })
    }
    let spanish = list("primero segundo tercero cuarto quinto sexto septimo octavo")
    let places = list("primer segundo tercer cuarto quinto sexto septimo octavo")
    let english = list("first second third fourth fifth sixth seventh eighth")
    let numbers = list("uno dos tres cuatro cinco seis siete ocho")
    let figures = list("one two three four five six seven eight")
    let letters = list("a b c d e f g h")
    return [
      family(
        .numbers,
        spanish.indices.map { i in
          (i == 0 ? ["primero de todo", "primero que nada"] : [])
            + [spanish[i], "en \(places[i]) lugar", "lo \(spanish[i]),"]
        }),
      family(
        .numbers,
        english.indices.map { i in
          (i == 0 ? ["first of all"] : []) + ["\(english[i])ly", "\(english[i])?"]
        }),
      family(
        .numbers,
        numbers.indices.map { i in
          ["numero", "punto", "paso"].flatMap { ["\($0) \(numbers[i])?", "\($0) \(i + 1)?"] }
            + ["number", "point", "step"].flatMap { ["\($0) \(figures[i])?", "\($0) \(i + 1)?"] }
        }),
      family(
        .numbers, numbers.indices.map { ["\(numbers[$0]),", "\(figures[$0]),", "\($0 + 1),"] }),
      family(.letters, letters.map { ["\($0),"] }),
      family(.options, letters.map { ["opcion \($0),", "option \($0),"] }),
    ]
  }()
  private static let closers = phrases("por ultimo|finalmente|lastly|finally")
  private static let bullets = phrases("bullet point|bullet|guion|viñeta|dash")
  private static let articles: Set<String> = [
    "el", "la", "lo", "un", "al", "del", "mi", "su", "the", "a", "my", "at",
  ]
  /// After these an ordinal is a date or a ranking: "primero de mayo", "segundo quedó Juan".
  private static let notItems = set(
    """
    de of que es son fue era esta va iba quedo queda llego termino is was came attempt try one \
    time thing half place
    """)
  private static let notBullets = set(
    "bajo medio largo corto de del que y en para es esta tecnico journal")
  private static let countable = set(
    """
    cosas puntos pasos tareas cambios temas problemas preguntas dudas opciones ideas motivos \
    razones objetivos errores fallos things points steps tasks changes topics problems questions \
    options reasons goals issues bugs items
    """)
  /// These continue the previous item instead of opening one.
  private static let continuations = set(
    "que porque pero aunque cuando donde si como sobre incluido which that but because if when")
  /// At a normal pace, 40 words are some 15 seconds: longer than that it is no longer an item.
  private static let longestItem = 40

  private func makeLists(_ draft: inout Draft) {
    let t = draft.tokens()
    var found = [(range: Range<Int>, text: String)]()
    func add(_ block: (range: Range<Int>, text: String)?) {
      guard let block, !found.contains(where: { $0.range.overlaps(block.range) }) else { return }
      found.append(block)
    }
    let openings = t.indices.filter { opensItem($0, t, draft) }
    for family in Self.families {
      for run in runs(family, openings, t, draft) {
        let isClosed = run.last!.number == 0
        add(
          block(run, family.look, t, draft)
            ?? (isClosed ? block(run.dropLast(), family.look, t, draft) : nil))
      }
    }
    let marks = bulletMarks(openings, t, draft)
    if !marks.isEmpty { add(block(marks, .bullets, t, draft)) }
    for i in t.indices.dropLast() where draft.gap(t[i], t[i + 1]) == ": " {
      add(series(after: i, t, draft))
    }
    for block in found.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
      draft.replace(block.range, with: block.text, .list)
    }
  }

  /// A marker opens a sentence, or follows a pause or an "y".
  private func opensItem(_ i: Int, _ t: [Token], _ draft: Draft) -> Bool {
    guard i > 0 else { return t[i].range.lowerBound == 0 }
    let gap = draft.gap(t[i - 1], t[i])
    guard gap.last?.isWhitespace == true else { return false }
    if t[i].startsSentence { return true }
    if Self.articles.contains(t[i - 1].lower) { return false }
    return gap.contains { ",:;".contains($0) } || Self.joiners.contains(t[i - 1].lower)
  }

  /// Markers in order from the first one: "primero", "segundo", "tercero".
  private func runs(_ family: Family, _ openings: [Int], _ t: [Token], _ draft: Draft)
    -> [[Marker]]
  {
    var markers = [Marker]()
    for i in openings where i >= markers.last?.words.upperBound ?? 0 {
      if let marker = marker(at: i, family, t, draft) { markers.append(marker) }
    }
    var out = [[Marker]]()
    var run = [Marker]()
    for (n, marker) in markers.enumerated() {
      if marker.number == 1 {
        out.append(run)
        run = [marker]
      } else if run.isEmpty {
        continue
      } else if marker.number == run.count + 1 {
        run.append(marker)
      } else if marker.number > 0 {
        run = []  // Out of order: nobody knows what is being counted.
      } else if run.count >= 2, markers.dropFirst(n + 1).first?.number != run.count + 1 {
        out.append(run + [marker])
        run = []
      }
    }
    return (out + [run]).filter { !$0.isEmpty }
  }

  private func marker(at i: Int, _ family: Family, _ t: [Token], _ draft: Draft) -> Marker? {
    func isItem(_ end: Int, _ pause: Phrase.Pause) -> Bool {
      guard end < t.count else { return false }
      if ",.:;".contains(draft.gap(t[end - 1], t[end]).first!) { return true }
      return draft.isAdjacent(t[end - 1], t[end]) && !Self.notItems.contains(t[end].fold)
        && (pause == .never || pause == .unannounced && isAfterColon(i, t, draft))
    }
    for (n, step) in family.steps.enumerated() {
      for phrase in step where phrase.words[0] == t[i].fold {
        let end = i + phrase.words.count
        if says(phrase.words, at: i, t, draft), isItem(end, phrase.pause) {
          return Marker(words: i..<end, number: n + 1)
        }
      }
    }
    guard let closer = Self.closers.first(where: { says($0, at: i, t, draft) }),
      isItem(i + closer.count, .never)
    else { return nil }
    return Marker(words: i..<i + closer.count, number: 0)
  }
  /// Inside a sentence that announced the list with a colon.
  private func isAfterColon(_ i: Int, _ t: [Token], _ draft: Draft) -> Bool {
    var k = i
    while k > 0, t[k - 1].sentence == t[i].sentence {
      if draft.gap(t[k - 1], t[k]).first == ":" { return true }
      k -= 1
    }
    return false
  }

  /// "tres cosas", "3 pasos": how many items the sentence of a word promises.
  private func promised(_ i: Int, _ t: [Token]) -> Int? {
    let numbers = ["dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho"]
    let figures = ["two", "three", "four", "five", "six", "seven", "eight"]
    var k = i
    while k >= 0, t[k].sentence == t[i].sentence {
      if Self.countable.contains(t[k].fold) {
        for word in t[..<k].suffix(2).reversed() where word.sentence == t[i].sentence {
          if let n = numbers.firstIndex(of: word.fold) ?? figures.firstIndex(of: word.fold) {
            return n + 2
          }
          if let n = Int(word.text), (2...8).contains(n) { return n }
        }
      }
      k -= 1
    }
    return nil
  }

  /// "Guion leche, guion pan, guion huevos". The first one opens a sentence or follows a colon, so
  /// a spelled name ("año, guion, mes") never starts a list.
  private func bulletMarks(_ openings: [Int], _ t: [Token], _ draft: Draft) -> [Marker] {
    var out = [Marker]()
    for i in openings {
      guard let phrase = Self.bullets.first(where: { says($0, at: i, t, draft) }),
        i + phrase.count < t.count, !Self.notBullets.contains(t[i + phrase.count].fold)
      else { continue }
      if out.isEmpty, !t[i].startsSentence, draft.gap(t[i - 1], t[i]).first != ":" { continue }
      out.append(Marker(words: i..<i + phrase.count, number: out.count + 1))
    }
    return out
  }

  private func block(_ marks: [Marker], _ look: Look, _ t: [Token], _ draft: Draft)
    -> (range: Range<Int>, text: String)?
  {
    let first = marks[0].words.lowerBound
    if marks.count < 3 {
      // Two are enough only when the list was announced, and with that many items.
      guard marks.count == 2, first > 0 else { return nil }
      let count = promised(first - 1, t)
      let isAnnounced = draft.gap(t[first - 1], t[first]).first == ":"
      guard count == 2 || count == nil && isAnnounced else { return nil }
    }
    var items = [Range<Int>]()
    for (n, mark) in marks.enumerated() {
      let start = look == .options ? mark.words.lowerBound : mark.words.upperBound
      var end = 0
      if n + 1 < marks.count {
        end = marks[n + 1].words.lowerBound
        if end > start, Self.joiners.contains(t[end - 1].lower) { end -= 1 }
      } else {
        let sentence = t[mark.words.upperBound].sentence
        end = t[start...].firstIndex { $0.sentence > sentence } ?? t.count
      }
      guard end > max(start, look == .options ? mark.words.upperBound : 0) else { return nil }
      items.append(start..<end)
    }
    return lines(items, from: first, look, t, draft)
  }

  /// "Hay tres cosas: arreglar el login, escribir los tests y avisar al equipo". Only when the
  /// number promised is the number found and every item is a phrase. Short series stay inline.
  private func series(after i: Int, _ t: [Token], _ draft: Draft)
    -> (range: Range<Int>, text: String)?
  {
    guard let count = promised(i, t), count >= 3 else { return nil }
    let end = t[i...].firstIndex { $0.sentence > t[i + 1].sentence } ?? t.count
    var items = [Range<Int>]()
    var start = i + 1
    for k in i + 1..<end where k + 1 == end || draft.gap(t[k], t[k + 1]) == ", " {
      items.append(start..<k + 1)
      start = k + 1
    }
    guard let last = items.popLast() else { return nil }
    if Self.joiners.contains(t[last.lowerBound].lower) {
      items.append(last.lowerBound + 1..<last.upperBound)
    } else {
      let joints = last.filter { Self.joiners.contains(t[$0].lower) }
      guard joints.count <= 1 else { return nil }
      if let joint = joints.first {
        items += [last.lowerBound..<joint, joint + 1..<last.upperBound]
      } else {
        items.append(last)
      }
    }
    guard items.count == count,
      items.allSatisfy({ $0.count >= 3 && !Self.continuations.contains(t[$0.lowerBound].fold) })
    else { return nil }
    return lines(items, from: i + 1, .bullets, t, draft)
  }

  /// Writes the items one per line. Nil when a line would cut a question, a quote or a bracket.
  private func lines(
    _ items: [Range<Int>], from first: Int, _ look: Look, _ t: [Token], _ draft: Draft
  ) -> (range: Range<Int>, text: String)? {
    var out = [String]()
    var high = 0
    for (n, item) in items.enumerated() {
      let words = t[item]
      let isSingle = words.first!.sentence == words.last!.sentence
      guard words.count <= Self.longestItem, words.last!.sentence - words.first!.sentence <= 2
      else { return nil }
      // From the opening marks of the first word to the closing marks of the last one.
      var low = words.first!.range.lowerBound
      let floor = item.lowerBound > 0 ? t[item.lowerBound - 1].range.upperBound : 0
      while low > floor, "¿¡([{\"'«“‘".contains(draft.chars[low - 1]) { low -= 1 }
      high = words.last!.range.upperBound
      while high < draft.chars.count, !draft.chars[high].isWhitespace { high += 1 }
      var body = Array(draft.chars[low..<high])
      while let last = body.last, ",;:".contains(last) { body.removeLast() }
      if isSingle, body.last == ".", body.dropLast().last != "." { body.removeLast() }
      guard Self.isBalanced(body), !body.contains(where: \.isNewline) else { return nil }
      let start = words.first!.range.lowerBound - low
      body.replaceSubrange(start...start, with: Array(capital(words.first!, draft)))
      let mark =
        switch look {
        case .numbers: "\(n + 1). "
        case .letters: "\(Character(UnicodeScalar(UInt8(97 + n)))). "
        case .bullets, .options: "- "
        }
      out.append(mark + String(body))
    }
    // A line break that is already there belongs to another change.
    var low = t[first].range.lowerBound
    var lead = ""
    if low > 0, !draft.chars[low - 1].isNewline {
      lead = "\n"
      low -= 1
      if draft.chars[low - 1] == "," {
        low -= 1
        lead = ":\n"
      }
    }
    var close = ""
    if high < draft.chars.count, !draft.chars[high].isNewline {
      close = "\n"
      high += 1
    }
    return (low..<high, lead + out.joined(separator: "\n") + close)
  }
  private static func isBalanced(_ text: [Character]) -> Bool {
    func count(_ c: Character) -> Int { text.count { $0 == c } }
    let pairs = ["¿?", "¡!", "()", "[]", "«»", "“”"]
    return pairs.allSatisfy { count($0.first!) == count($0.last!) }
      && count("\"") % 2 == 0 && count("`") % 2 == 0
  }

  // MARK: Paragraphs

  /// Half a minute of speech is about 75 words. Below that one block still reads well.
  private static let longText = (words: 80, sentences: 6)
  private struct Opener {
    let words: [String]
    let needsPause: Bool
    /// What must have been said since the last break.
    let after: (words: Int, sentences: Int)
  }
  private static let openers: [Opener] =
    phrases(
      """
      otra cosa|otro tema|por otro lado|por otra parte|aparte de eso|cambiando de tema|por ultimo\
      |en cuanto a|another thing|on another note|on the other hand|apart from that|lastly
      """
    ).map { Opener(words: $0, needsPause: false, after: (25, 2)) }
    // These join sentences more often than they change the topic.
    + [("ademas", false), ("luego", true), ("also", true)].map {
      Opener(words: [$0.0], needsPause: $0.1, after: (40, 3))
    }
  /// "Por un lado" and "por otro lado" belong together.
  private static let pairs = phrases("por un lado|por una parte|on the one hand|on one hand")
  private static let halves = phrases("por otro lado|por otra parte|on the other hand")

  private func splitParagraphs(_ draft: inout Draft) {
    let t = draft.tokens()
    guard t.count >= Self.longText.words, t.last!.sentence + 1 >= Self.longText.sentences else {
      return
    }
    let lists = draft.edits.filter { $0.kind == .list }.map(\.range)
    var breaks = [Token]()
    var start = 0
    for i in t.indices.dropFirst() where t[i].startsSentence {
      let gap = draft.gap(t[i - 1], t[i])
      if gap.contains("\n") || lists.contains(where: { $0.contains(t[i].range.lowerBound) }) {
        start = i
        continue
      }
      guard gap.last == " ",
        let opener = Self.openers.first(where: { says($0.words, at: i, t, draft) })
      else { continue }
      let next = i + opener.words.count
      let rest = t.indices.dropFirst(i + 1).first { draft.gap(t[$0 - 1], t[$0]).contains("\n") }
      guard next < t.count, !opener.needsPause || draft.gap(t[next - 1], t[next]) == ", ",
        i - start >= opener.after.words,
        t[i].sentence - t[start].sentence >= opener.after.sentences,
        (rest ?? t.count) - i >= 10,
        // "Otra cosa es el precio" goes on with the same topic.
        !(opener.words == ["otra", "cosa"] && ["es", "seria", "distinta"].contains(t[next].fold)),
        !(Self.halves.contains(opener.words)
          && (start..<i).contains { k in Self.pairs.contains { says($0, at: k, t, draft) } })
      else { continue }
      breaks.append(t[i])
      start = i
    }
    for token in breaks.reversed() {
      let low = token.range.lowerBound
      draft.replace(low - 1..<low, with: "\n\n", .format)
    }
  }
}
