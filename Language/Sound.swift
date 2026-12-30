/// A listed word with the ways it may sound to a Spanish recognizer.
struct Term: Sendable {
  let text: String
  let words: [String]
  let keys: [[UInt8]]
  init(_ text: String) {
    self.text = text
    let folded = fold(text)
    words = folded.split(whereSeparator: \.isWhitespace).map(String.init)
    var forms = [folded, Sound.anglicized(text)]
    forms += Sound.spoken[folded] ?? []
    var seen = Set<[UInt8]>()
    keys = forms.map(Sound.key).filter { !$0.isEmpty && seen.insert($0).inserted }
  }
  /// 0...1, by spelling or by spoken form, whichever is closer.
  func resemblance(_ key: [UInt8]) -> Double {
    keys.reduce(0) { max($0, Sound.similarity(key, $1)) }
  }
}

enum Sound {
  /// Spoken forms that spelling rules cannot derive.
  static let spoken: [String: [String]] = [
    "readme": ["ridmi", "redmi", "ritmi"], "merge": ["merch"], "json": ["yeison", "jeison"],
    "github": ["guitjab", "gitjab"], "commit": ["comit", "comis"], "supabase": ["supabeis"],
    "rebase": ["ribeis", "revase"], "pull request": ["pul riquest", "pool requeste"],
    "staging": ["esteiyin", "steiyin"], "hook": ["juk"], "sidebar": ["saidbar"],
    "deploy": ["diploi"], "backend": ["baquen"], "frontend": ["fronten"], "linter": ["linte"],
    "login": ["loguin"],
  ]

  private static func isFront(_ c: UInt8?) -> Bool { c == 101 || c == 105 || c == 121 }

  /// Collapses letters that sound alike in Spanish: b/v, c/k/qu, s/z, y/i, silent h.
  static func key(_ text: some StringProtocol) -> [UInt8] {
    let s = fold(text).replacing("ñ", with: "ni").utf8.filter {
      ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57)
    }
    var out = [UInt8]()
    out.reserveCapacity(s.count)
    var i = 0
    func at(_ j: Int) -> UInt8? { j < s.count ? s[j] : nil }
    func put(_ letters: StaticString) {
      letters.withUTF8Buffer { for c in $0 where out.last != c { out.append(c) } }
    }
    while i < s.count {
      let c = s[i]
      let next = at(i + 1)
      var width = 1
      switch c {
      case UInt8(ascii: "c"), UInt8(ascii: "s"):
        if next == UInt8(ascii: "h") {
          put("X")
          width = 2
        } else if c == UInt8(ascii: "s") || isFront(next) {
          put("s")
        } else {
          put("k")
        }
      case UInt8(ascii: "q"):
        put("k")
        if next == UInt8(ascii: "u"), isFront(at(i + 2)) { width = 2 }
      case UInt8(ascii: "p") where next == UInt8(ascii: "h"):
        put("f")
        width = 2
      case UInt8(ascii: "g"):
        if next == UInt8(ascii: "u"), isFront(at(i + 2)) {
          put("g")
          width = 2
        } else if isFront(next) {
          put("J")
        } else {
          put("g")
        }
      case UInt8(ascii: "o") where next == c:
        put("u")
        width = 2
      case UInt8(ascii: "e") where next == c:
        put("i")
        width = 2
      case UInt8(ascii: "h"): break
      case UInt8(ascii: "j"): put("J")
      case UInt8(ascii: "z"): put("s")
      case UInt8(ascii: "v"): put("b")
      case UInt8(ascii: "w"): put("u")
      case UInt8(ascii: "y"): put("i")
      case UInt8(ascii: "x"): put("ks")
      default: if out.last != c || c < 58 { out.append(c) }
      }
      i += width
    }
    return out
  }

  /// Rough Spanish spelling of an English word, for terms without a known spoken form.
  static func anglicized(_ text: String) -> String {
    pieces(text).map { piece in
      var w = piece
      for (a, b) in [
        ("tion", "shon"), ("igh", "ai"), ("ee", "i"), ("ea", "i"), ("oo", "u"), ("ou", "au"),
        ("ow", "au"), ("ay", "ei"), ("ck", "k"),
      ] { w = w.replacing(a, with: b) }
      var c = Array(w)
      let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
      if c.count > 3, c.last == "e", !vowels.contains(c[c.count - 2]) {
        let consonant = c[c.count - 2]
        c.removeLast()
        if consonant == "g" { c.replaceSubrange((c.count - 1)..., with: "ch") }
        let v = c.count - (consonant == "g" ? 3 : 2)
        if c.count > 2, !vowels.contains(c[v - 1]) {
          if c[v] == "a" { c.replaceSubrange(v...v, with: "ei") }
          if c[v] == "i" { c.replaceSubrange(v...v, with: "ai") }
        }
      }
      return String(c)
    }.joined()
  }

  /// Splits `getUserById`, `user_id` or `pull request` into lowercase parts.
  static func pieces(_ text: String) -> [String] {
    var out = [String]()
    var part = ""
    var previous: Character?
    for c in text {
      let isBreak = !(c.isLetter || c.isNumber)
      if isBreak || (c.isUppercase && previous?.isLowercase == true) {
        if !part.isEmpty { out.append(fold(part)) }
        part = ""
      }
      if !isBreak { part.append(c) }
      previous = c
    }
    if !part.isEmpty { out.append(fold(part)) }
    return out
  }

  static func similarity(_ a: [UInt8], _ b: [UInt8]) -> Double {
    guard !a.isEmpty, !b.isEmpty else { return 0 }
    let longest = max(a.count, b.count)
    if abs(a.count - b.count) * 2 > longest { return 0 }
    var row = Array(0...b.count)
    for i in a.indices {
      var diagonal = row[0]
      row[0] = i + 1
      for j in b.indices {
        let above = row[j + 1]
        row[j + 1] = min(above + 1, row[j] + 1, diagonal + (a[i] == b[j] ? 0 : 1))
        diagonal = above
      }
    }
    return 1 - Double(row[b.count]) / Double(longest)
  }

  private static let endings: Set<String> = Set(
    "s es a as o os e an en ar er ir amos emos aste aron aba ado ada ados adas ando ido ida iendo io ea eas ean ear eo eado eada eando ee een ed d r ing ers iza izar izado ize i ia"
      .split(separator: " ").map(String.init) + [""])
  /// "commits" and "mergear" are forms of a term, not mistakes.
  static func isInflection(_ a: String, _ b: String) -> Bool {
    let x = Array(fold(a))
    let y = Array(fold(b))
    var n = 0
    while n < x.count, n < y.count, x[n] == y[n] { n += 1 }
    // An ending may start inside the common part: "revisa" and "revisar" share the "a".
    for cut in stride(from: n, through: max(3, n - 2), by: -1) where cut <= n {
      if endings.contains(String(x[cut...])), endings.contains(String(y[cut...])) { return true }
    }
    return false
  }
}
