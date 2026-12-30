import Foundation
import NaturalLanguage

/// Lowercase without accents. `ñ` is a letter of its own, so it survives.
func fold(_ word: some StringProtocol) -> String {
  let lower = word.lowercased()
  if lower.utf8.allSatisfy({ $0 < 128 }) { return lower }
  return lower.split(separator: "ñ", omittingEmptySubsequences: false).map {
    $0.folding(options: .diacriticInsensitive, locale: nil)
  }.joined(separator: "ñ")
}

/// Tells valid words from misheard ones. It errs towards "valid", which leaves the text alone.
public struct Lexicon: Sendable {
  public enum Status: Sendable, Equatable {
    case ready
    /// macOS lacks a word list. Without both, every word counts as valid and is left alone.
    case missing(spanish: Bool, english: Bool)
  }
  public let status: Status
  public var ready: Bool { status == .ready }
  private let spanish, english: @Sendable (String) -> Bool

  /// A nil list stands for one that macOS could not provide.
  public init(
    spanish: (@Sendable (String) -> Bool)?, english: (@Sendable (String) -> Bool)?
  ) {
    status =
      spanish != nil && english != nil
      ? .ready : .missing(spanish: spanish == nil, english: english == nil)
    self.spanish = spanish ?? { _ in true }
    self.english = english ?? { _ in true }
  }
  /// Asks macOS again. Use it to retry after `missing`; otherwise `system` is enough.
  public static func load() -> Lexicon {
    let lists = WordLists()
    func check(_ list: NLEmbedding?) -> (@Sendable (String) -> Bool)? {
      guard list != nil else { return nil }
      let isSpanish = list === lists.spanish
      return { lists.contains($0, isSpanish ? lists.spanish : lists.english) }
    }
    return Lexicon(spanish: check(lists.spanish), english: check(lists.english))
  }
  public static let system = load()

  func isSpanish(_ word: String) -> Bool {
    let w = word.lowercased()
    guard ready else { return true }
    if Words.extra.contains(w) || spanish(w) { return true }
    let plain = fold(w)
    if plain != w, spanish(plain) { return true }
    if accented(w).contains(where: spanish) { return true }
    return hasSpanishForm(w) || hasClitic(plain)
  }
  func isEnglish(_ word: String) -> Bool {
    let w = word.lowercased()
    if !ready || english(w) { return true }
    for (ending, stems) in [
      ("ies", ["y"]), ("es", ["", "e"]), ("s", [""]), ("ed", ["", "e"]), ("ing", ["", "e"]),
      ("ly", [""]), ("er", ["", "e"]), ("'s", [""]), ("n't", [""]),
    ] where w.hasSuffix(ending) && w.count >= ending.count + 3 {
      let stem = w.dropLast(ending.count)
      if stems.contains(where: { english(stem + $0) }) { return true }
    }
    return false
  }
  /// Words no automatic change may replace.
  func isGuarded(_ word: String, inEnglish: Bool) -> Bool {
    Words.names.contains(fold(word)) || (inEnglish ? isEnglish(word) : isSpanish(word))
  }

  private func accented(_ word: String) -> [String] {
    let marks: [Character: Character] = ["a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"]
    let letters = Array(word)
    return letters.indices.compactMap { i in
      marks[letters[i]].map { mark in
        var copy = letters
        copy[i] = mark
        return String(copy)
      }
    }
  }
  private func hasClitic(_ word: String) -> Bool {
    let clitics = ["nos", "los", "las", "les", "me", "te", "se", "lo", "la", "le", "os"]
    let short: Set<String> = ["da", "di", "ve", "pon", "ten", "haz", "sal", "ven", "dar", "ver"]
    func strip(_ w: Substring, _ depth: Int) -> Bool {
      for clitic in clitics where w.hasSuffix(clitic) {
        let base = w.dropLast(clitic.count)
        if short.contains(String(base)) { return true }
        if base.count > 3, spanish(String(base)) || hasSpanishForm(String(base)) { return true }
        if depth > 0, strip(base, depth - 1) { return true }
      }
      return false
    }
    return strip(word[...], 1)
  }
  private func hasSpanishForm(_ word: String) -> Bool {
    func known(_ stem: Substring, _ endings: [String]) -> Bool {
      stem.count >= 3 && endings.contains { spanish(stem + $0) }
    }
    for (suffix, endings) in Self.forms where word.hasSuffix(suffix) {
      if known(word.dropLast(suffix.count), endings) { return true }
    }
    return false
  }
  private static let forms: [(String, [String])] = {
    let ar =
      "o as a amos áis an é aste ó asteis aron aba abas ábamos abais aban ase ases ásemos asen ara aras áramos aran e es emos éis en ando ado ada ados adas ad"
    let er =
      "o es e emos éis en imos ís í iste ió isteis ieron ía ías íamos íais ían iera ieras iéramos ieran iese ieses iésemos iesen a as amos áis an iendo ido ida idos idas ed id"
    let future = "é ás á emos éis án ía ías íamos íais ían"
    let list = { (s: String) in s.split(separator: " ").map(String.init) }
    return list(ar).map { ($0, ["ar"]) } + list(er).map { ($0, ["er", "ir"]) }
      + list(future).map { ($0, [""]) }
      + [
        ("s", [""]), ("es", [""]), ("ces", ["z"]), ("mente", ["", "o", "a", "e"]),
        ("ito", ["o", "e", ""]), ("ita", ["a", "e", ""]), ("itos", ["o", "e", ""]),
        ("itas", ["a", "e", ""]), ("ísimo", ["o", "e", ""]), ("ísima", ["a", "o", "e"]),
        ("que", ["car"]), ("ques", ["car"]), ("quen", ["car"]), ("quemos", ["car"]),
        ("qué", ["car"]),
        ("gue", ["gar"]), ("gues", ["gar"]), ("guen", ["gar"]), ("guemos", ["gar"]),
        ("gué", ["gar"]), ("ce", ["zar"]), ("ces", ["zar"]), ("cen", ["zar"]), ("cé", ["zar"]),
      ]
  }()
}

private final class WordLists: @unchecked Sendable {
  let spanish = NLEmbedding.wordEmbedding(for: .spanish)
  let english = NLEmbedding.wordEmbedding(for: .english)
  private let lock = NSLock()
  func contains(_ word: String, _ list: NLEmbedding?) -> Bool {
    lock.withLock { list?.contains(word) ?? false }
  }
}

private func set(_ text: String) -> Set<String> {
  Set(text.split(whereSeparator: \.isWhitespace).map(String.init))
}

enum Words {
  static let negations = set(
    "no ni nunca jamás jamas nada nadie ningún ningun ninguno ninguna ningunos ningunas sin tampoco apenas excepto salvo not never none nobody nothing neither nor without cannot can't don't doesn't didn't won't isn't aren't wasn't weren't shouldn't wouldn't couldn't haven't hasn't hadn't mustn't dont cant wont except"
  )
  static let numbers = set(
    "cero uno dos tres cuatro cinco seis siete ocho nueve diez once doce trece catorce quince dieciséis dieciseis diecisiete dieciocho diecinueve veinte veintiuno veintiún veintiuna veintidós veintidos veintitrés veintitres veinticuatro veinticinco veintiséis veintiseis veintisiete veintiocho veintinueve treinta cuarenta cincuenta sesenta setenta ochenta noventa cien ciento cientos doscientos doscientas trescientos trescientas cuatrocientos cuatrocientas quinientos quinientas seiscientos seiscientas setecientos setecientas ochocientos ochocientas novecientos novecientas mil miles millón millones medio media cuarto doble triple zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred thousand million billion half quarter"
  )
  static let days = set("lunes martes miercoles jueves viernes sabado domingo hoy mañana pasado")
  static let months = set(
    "enero febrero marzo abril mayo junio julio agosto septiembre setiembre octubre noviembre diciembre"
  )
  static let dayNumbers: [String: Int] = [
    "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9,
    "diez": 10, "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15, "dieciseis": 16,
    "diecisiete": 17, "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veintiuno": 21,
    "veintidos": 22, "veintitres": 23, "veinticuatro": 24, "veinticinco": 25, "veintiseis": 26,
    "veintisiete": 27, "veintiocho": 28, "veintinueve": 29, "treinta": 30,
  ]
  static let spanishCommon = set(
    "el la los las un una unos unas de del al que y en con por para se lo le les su sus mi tu es son está están hay como más pero este esta esto ese esa eso si sí ya cuando donde porque muy también todo todos hace haz ha he era fue ser qué cómo dónde yo te nos"
  )
  static let englishCommon = set(
    "the an of and to in is are was were be been you your we they it its it's this that these those with for from at by on or but if then when where what which who how why can could should would will do does did has have had not my our their his her him them i'm we're let's please before after into about there so just get make"
  )
  static let commandLine = set(
    "git npm npx yarn pnpm bun docker sudo rm cd ls curl ssh scp brew kubectl cargo pip pip3 python python3 node chmod chown mkdir grep sed awk make swift go terraform helm gh"
  )
  /// Everyday words the system list lacks.
  static let extra = set(
    "finde repo repos nodo nodos claudio jamaica mérida lucas porfa pásale refactura vídeo vídeos tuit tuits wasap móvil táper cole peli pelis boli bolis súper bici"
  )
  /// First names, places and teams close to technical terms, plus the most frequent names.
  static let names = set(
    """
    inter milan jason jackson hudson judson nelson edison mason claudia claudio marge margie
    mercedes mérida merida jamaica jaime jordi jorge jose josé juan javier julia julio laura lucas
    lucia lucía luis luisa marcos maria maría mario marta martin martín mateo miguel monica mónica
    natalia nicolas nicolás nuria olga oscar óscar pablo paco patricia paula pedro pepe pilar rafa
    rafael ramon ramón raquel raul raúl ricardo roberto rocio rocío rosa ruben rubén sandra santi
    santiago sara sergio silvia sofia sofía susana teresa tomas tomás vicente victor víctor xavi
    adrian adrián alba alberto alejandro alex alicia alvaro álvaro ana andrea andres andrés angel
    ángel antonio beatriz belen belén blanca bruno carla carlos carmen cesar césar clara cristina
    cristian dani daniel david diego eduardo elena emilio enrique esther eva fernando fran francisco
    gabriel gema gloria gonzalo hector héctor hugo ignacio ines inés irene isabel ivan iván jesus
    jesús joaquin joaquín manolo manuel lola leo leon león lorena marina noa noelia oliver
    john james mary linda karen kevin brian mike michael matthew matt steve steven peter paul mark
    marc tom jerry jack jake josh emma emily sarah anna kate chris christian robert richard william
    george henry harry charlie sam ben dan nick tony frank frankie sidney sydney cindy sandy randy
    andy wendy redmond hooke cook merche mery mercy slade logan lina lino dexter codi cody
    madrid barcelona sevilla valencia bilbao malaga málaga granada zaragoza roma paris parís londres
    berlin berlín lisboa napoles nápoles juventus betis celta osasuna getafe girona liverpool
    chelsea arsenal boca renault stanley stella
    """)
}
