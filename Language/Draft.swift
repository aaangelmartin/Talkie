import Contracts
import Foundation

public struct Revision: Sendable, Equatable, Codable {
  public private(set) var text: String
  /// Sorted and without overlaps, so each one can be undone alone.
  public private(set) var edits: [Edit]
  public init(text: String, edits: [Edit]) {
    self.text = text
    self.edits = edits
  }
  public func reverting(_ index: Int) -> Revision {
    guard edits.indices.contains(index) else { return self }
    var copy = self
    let edit = copy.edits.remove(at: index)
    var chars = Array(text)
    let old = Array(edit.before)
    chars.replaceSubrange(edit.range, with: old)
    copy.text = String(chars)
    let shift = old.count - edit.range.count
    for i in index..<copy.edits.count { copy.edits[i].range.shift(shift) }
    return copy
  }
  public var original: String {
    edits.indices.reversed().reduce(self) { $0.reverting($1) }.text
  }
}

extension Range<Int> {
  mutating func shift(_ by: Int) { self = lowerBound + by..<upperBound + by }
}

struct Token {
  let range: Range<Int>
  let text, lower, fold: String
  let sentence: Int
  let startsSentence: Bool
  /// Paths, commands, quotes, URLs, code and figures: rules must leave them alone.
  var shielded: Bool
  /// Shielded only by its inner capitals or figures: "ChatGpt", "T3".
  var isPlainName = false
  /// The command line tool named just before, when this is where its action goes.
  var tool: String?
  var isLocked: Bool {
    shielded || Words.negations.contains(lower) || Words.numbers.contains(lower)
  }
  var isCapitalized: Bool { text.first?.isUppercase == true }
}

/// The text being edited, with a record of every change.
struct Draft {
  private(set) var chars: [Character]
  private(set) var edits = [Edit]()
  let lexicon: Lexicon
  /// The tokens of the current text, kept until the next change.
  private final class Memo { var tokens: [Token]? }
  private var memo = Memo()
  init(_ text: String, lexicon: Lexicon) {
    chars = Array(text)
    self.lexicon = lexicon
  }
  var text: String { String(chars) }
  var revision: Revision { Revision(text: text, edits: edits) }

  mutating func replace(_ range: Range<Int>, with new: String, _ kind: Edit.Kind) {
    let fresh = Array(new)
    guard Array(chars[range]) != fresh else { return }
    memo = Memo()
    let touched = edits.indices.filter {
      let e = edits[$0].range
      guard e.lowerBound <= range.upperBound, range.lowerBound <= e.upperBound else { return false }
      return e.isEmpty || range.isEmpty || e.overlaps(range)
    }
    var low = range.lowerBound
    var high = range.upperBound
    for i in touched {
      low = min(low, edits[i].range.lowerBound)
      high = max(high, edits[i].range.upperBound)
    }
    var before = ""
    var at = low
    for i in touched {
      before += String(chars[at..<edits[i].range.lowerBound]) + edits[i].before
      at = edits[i].range.upperBound
    }
    before += String(chars[at..<high])
    let shift = fresh.count - range.count
    chars.replaceSubrange(range, with: fresh)
    let first = touched.first ?? edits.firstIndex { $0.range.lowerBound >= high } ?? edits.count
    edits.removeSubrange(first..<first + touched.count)
    for i in first..<edits.count { edits[i].range.shift(shift) }
    let span = low..<high + shift
    if String(chars[span]) != before {
      edits.insert(Edit(range: span, before: before, kind: kind), at: first)
    }
  }

  private static let opening = Set<Character>("¿¡([{\"'«“‘")
  private static let closing = Set<Character>(".,;:?!)]}\"'»”’…")
  private static let code = Set<Character>("/\\_@=<>{}$~`#|*&+%")

  func tokens() -> [Token] {
    if let known = memo.tokens { return known }
    let fresh = split()
    memo.tokens = fresh
    return fresh
  }
  private func split() -> [Token] {
    var out = [Token]()
    var i = 0
    var sentence = 0
    var starts = true
    var quote: Character?
    while i < chars.count {
      if chars[i].isWhitespace {
        if chars[i].isNewline, !starts {
          sentence += 1
          starts = true
        }
        i += 1
        continue
      }
      var end = i
      while end < chars.count, !chars[end].isWhitespace { end += 1 }
      var low = i
      var high = end
      while low < high, Self.opening.contains(chars[low]) { low += 1 }
      while high > low, Self.closing.contains(chars[high - 1]) { high -= 1 }
      var quoted = quote != nil
      for c in chars[i..<end] {
        if let open = quote {
          if c == (open == "«" ? "»" : open == "“" ? "”" : open) { quote = nil }
        } else if "«“\"`".contains(c) {
          quote = c
          quoted = true
        }
      }
      if low < high {
        let core = chars[low..<high]
        let text = String(core)
        var shield = quoted || core.first == "-"
        let isPlain = !shield && core.allSatisfy { $0.isLetter || $0.isNumber }
        var previous: Character?
        for c in core {
          if Self.code.contains(c) || c.isNumber || c == "." || c == ":"
            || (c.isUppercase && previous?.isLowercase == true)
          {
            shield = true
          }
          previous = c
        }
        out.append(
          Token(
            range: low..<high, text: text, lower: text.lowercased(), fold: Language.fold(text),
            sentence: sentence, startsSentence: starts, shielded: shield,
            isPlainName: isPlain))
        starts = false
      }
      if !starts, chars[high..<end].contains(where: { ".?!…".contains($0) }) {
        sentence += 1
        starts = true
      }
      i = end
    }
    shieldCommands(&out)
    return out
  }

  /// "git push origin": from the tool name up to punctuation or a Spanish word.
  private func shieldCommands(_ t: inout [Token]) {
    var sentences = Set<Int>()
    var i = 0
    while i + 1 < t.count {
      // A capital only starts the sentence: "Git merge main". "Swift" elsewhere is a name.
      let name = t[i].startsSentence && Tools.actions[t[i].lower] != nil ? t[i].lower : t[i].text
      guard Words.commandLine.contains(name), isAdjacent(t[i], t[i + 1]),
        !(t[i].fold == "git" && t[i + 1].fold == "hub")
      else {
        i += 1
        continue
      }
      if !t[i].shielded, !t[i + 1].shielded, t[i + 1].text.allSatisfy(\.isLetter),
        !Words.spanishCommon.contains(t[i + 1].lower),
        !Words.englishCommon.contains(t[i + 1].lower),
        !t[i + 1].isLocked, Tools.actions[name] != nil || Tools.others.contains(name)
      {
        t[i + 1].tool = name
      }
      // A misheard action may look Spanish; what follows it is still a command.
      var j = t[i + 1].tool == nil ? i + 1 : i + 2
      while j < t.count, isAdjacent(t[j - 1], t[j]), !["and", "then"].contains(t[j].lower),
        t[j].shielded
          || !(Words.spanishCommon.contains(t[j].lower) || lexicon.isSpanish(t[j].lower))
      { j += 1 }
      if j > i + 1 {
        for k in i..<j {
          t[k].shielded = true
          t[k].isPlainName = false
        }
        sentences.insert(t[i].sentence)
      }
      i = j
    }
    // "git merge de la rama merch": there it is the name of a branch.
    for k in t.indices.dropFirst() where sentences.contains(t[k].sentence) {
      if ["rama", "branch", "archivo", "fichero", "file", "carpeta", "folder"]
        .contains(t[k - 1].lower), isAdjacent(t[k - 1], t[k])
      {
        t[k].shielded = true
        t[k].isPlainName = false
      }
    }
  }

  func gap(_ a: Token, _ b: Token) -> String {
    String(chars[a.range.upperBound..<b.range.lowerBound])
  }
  func isAdjacent(_ a: Token, _ b: Token) -> Bool {
    b.range.lowerBound == a.range.upperBound + 1 && chars[a.range.upperBound] == " "
  }
  func isRun(_ t: ArraySlice<Token>) -> Bool {
    zip(t, t.dropFirst()).allSatisfy { isAdjacent($0, $1) }
  }

  /// Sentences written mostly in English, where the Spanish rules stay off.
  func englishSentences(_ tokens: [Token]) -> Set<Int> {
    var out = Set<Int>()
    for group in tokens.chunked(by: { $0.sentence == $1.sentence }) {
      let en = group.count { Words.englishCommon.contains($0.lower) }
      let es = group.count { Words.spanishCommon.contains($0.lower) }
      if en == 0, es == 0 {
        let words = group.filter { !$0.shielded }
        let english = words.count { lexicon.isEnglish($0.lower) }
        if english > words.count(where: { lexicon.isSpanish($0.lower) }) {
          out.insert(group[0].sentence)
        }
      } else if en > es {
        out.insert(group[0].sentence)
      }
    }
    return out
  }
}

extension Array {
  func chunked(by same: (Element, Element) -> Bool) -> [[Element]] {
    var out = [[Element]]()
    for item in self {
      if let last = out.last?.last, same(last, item) {
        out[out.count - 1].append(item)
      } else {
        out.append([item])
      }
    }
    return out
  }
}
