import Foundation

/// One change to the text. `range` counts characters of the final text.
public struct Edit: Sendable, Equatable, Codable {
  public enum Kind: String, Sendable, Codable, CaseIterable {
    case fusion, term, symbol, filler, repetition, correction, format, list, punctuation, style
    case snippet
  }
  public internal(set) var range: Range<Int>
  public internal(set) var before: String
  public internal(set) var kind: Kind
}

public struct Revision: Sendable, Equatable, Codable {
  public private(set) var text: String
  /// Sorted and without overlaps, so each one can be undone alone.
  public private(set) var edits: [Edit]
  init(text: String, edits: [Edit]) {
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
  init(_ text: String, lexicon: Lexicon) {
    chars = Array(text)
    self.lexicon = lexicon
  }
  var text: String { String(chars) }
  var revision: Revision { Revision(text: text, edits: edits) }

  mutating func replace(_ range: Range<Int>, with new: String, _ kind: Edit.Kind) {
    let fresh = Array(new)
    guard Array(chars[range]) != fresh else { return }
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
            sentence: sentence, startsSentence: starts, shielded: shield))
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
    var i = 0
    while i < t.count {
      let isGitHub = t[i].fold == "git" && i + 1 < t.count && t[i + 1].fold == "hub"
      if Words.commandLine.contains(t[i].text), !isGitHub {
        var j = i + 1
        while j < t.count, isAdjacent(t[j - 1], t[j]),
          t[j].shielded
            || !(Words.spanishCommon.contains(t[j].lower) || lexicon.isSpanish(t[j].lower))
        { j += 1 }
        if j > i + 1 {
          for k in i..<j { t[k].shielded = true }
          i = j
          continue
        }
      }
      i += 1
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
