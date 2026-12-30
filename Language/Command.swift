import Contracts

/// Orders count only when they are everything that was said.
enum Command {
  private static let orders: [String: Intent] = [
    "borra eso": .deleteLast, "borra esto": .deleteLast, "borralo": .deleteLast,
    "elimina eso": .deleteLast, "delete that": .deleteLast, "scratch that": .deleteLast,
    "envialo": .send, "envialo ya": .send, "enviar mensaje": .send, "envia el mensaje": .send,
    "send it": .send, "send that": .send, "send the message": .send,
    "cancela": .discard, "cancelar": .discard, "cancelalo": .discard, "cancela el dictado": .discard,
    "cancela eso": .discard, "olvidalo": .discard, "dejalo": .discard,
    "cancel": .discard, "cancel that": .discard, "never mind": .discard, "forget it": .discard,
    "nueva linea": .newline, "salto de linea": .newline, "new line": .newline, "newline": .newline,
  ]
  private static func phrase(_ draft: Draft) -> String {
    let words = draft.tokens().map(\.fold)
    return words.drop { Cleanup.fillers.contains($0) }.joined(separator: " ")
  }
  static func parse(_ draft: Draft) -> Intent? {
    // A question or a quote talks about the order instead of giving it.
    guard draft.chars.count < 40, !draft.chars.contains(where: { "¿?\"«“`".contains($0) }) else {
      return nil
    }
    return orders[phrase(draft)]
  }

  /// "mi correo" alone, or "inserta mi correo". Never inside a longer sentence.
  static func snippet(_ draft: Draft, _ snippets: [String: String]) -> String? {
    guard !snippets.isEmpty, draft.chars.count < 80, !draft.chars.contains("?") else { return nil }
    let said = phrase(draft)
    for (name, text) in snippets.sorted(by: { $0.key < $1.key }) {
      let key = Draft(name, lexicon: draft.lexicon).tokens().map(\.fold).joined(separator: " ")
      guard !key.isEmpty, said.hasSuffix(key) else { continue }
      if ["", "inserta ", "pega ", "escribe ", "insert ", "paste "].contains(
        String(said.dropLast(key.count)))
      {
        return text
      }
    }
    return nil
  }

  private static let alone: Set<String> = [
    "traducelo", "traducela", "traducelos", "resumelo", "resumela", "acortalo", "acortala",
    "reescribelo", "reescribela", "corrigelo", "corrigela", "simplificalo", "simplificala",
    "amplialo", "ampliala", "hazlo", "hazla", "ponlo", "ponla", "conviertelo", "conviertela",
  ]
  private static let verbs: Set<String> = [
    "traduce", "resume", "acorta", "reescribe", "corrige", "simplifica", "amplia", "convierte",
    "mejora", "haz", "pon", "translate", "summarize", "shorten", "rewrite", "fix", "simplify",
    "expand", "make", "turn", "rephrase", "improve",
  ]
  private static let objects: Set<String> = [
    "esto", "eso", "this", "it", "seleccion", "selection", "parrafo", "paragraph", "texto", "text",
    "ortografia", "gramatica", "grammar", "spelling",
  ]
  /// An instruction about the selected text: a rewriting verb aimed at "this", at the start.
  static func isRewrite(_ draft: Draft) -> Bool {
    let words = draft.tokens().map(\.fold).drop { $0 == "por" || $0 == "favor" || $0 == "please" }
    guard let first = words.first, words.count <= 20, !draft.chars.contains("?") else {
      return false
    }
    if alone.contains(first) {
      return !["hazlo", "hazla", "ponlo", "ponla"].contains(first)
        || ["mas", "menos", "en", "como"].contains(words.dropFirst().first ?? "")
    }
    return verbs.contains(first) && words.dropFirst().prefix(3).contains { objects.contains($0) }
  }
}
