import Contracts
/// Repairs the one word of a command that names the action: "git merch" is "git merge".
/// Everything after it (flags, paths, branches, files, figures) is never touched.
struct Tools {
  let terms: [Term]
  let learned: Learned

  /// Actions this may write, by tool.
  static let actions: [String: [String]] = {
    let npm = "audit ci exec init install link outdated run start test update version"
    return [
      "git":
        "add bisect blame branch checkout clone commit diff fetch init log merge pull push rebase remote restore revert show stash status submodule switch tag worktree",
      "npm": npm, "pnpm": npm, "yarn": npm, "bun": npm,
      "swift": "build package run test",
      "docker":
        "build compose exec images inspect login logs ps pull push restart run start stop tag",
      "brew": "doctor info install list search services tap update upgrade",
    ].mapValues { $0.split(separator: " ").map(String.init) }
  }()
  /// Tools without a list here: only a listed word that the second transcript also heard.
  static let others: Set<String> = ["cargo", "gh", "helm", "kubectl", "pip", "terraform"]
  /// Actions that lose data or go public: they compete with the rest but are never written.
  private static let risky = Set(
    "clean cleanup delete down drop kill prune publish remove reset rm rmi uninstall unpublish"
      .split(separator: " ").map(String.init))
  /// With any of these in the sentence, a wrong guess would be too expensive.
  private static let destructive = risky.union([
    "force", "--force", "--force-with-lease", "-f", "-rf", "-fr", "hard", "--hard", "-d",
    "--delete",
    "destroy", "truncate", "forzado", "borra", "elimina",
  ])

  /// - Parameter onlyConfirmed: literal mode, where only the second transcript may change a word.
  func apply(biased: String?, onlyConfirmed: Bool, to draft: inout Draft) {
    let tokens = draft.tokens()
    guard tokens.contains(where: { $0.tool != nil }) else { return }
    let second = biased.map { Draft($0, lexicon: draft.lexicon).tokens() } ?? []
    let english = draft.englishSentences(tokens)
    var seen = [String: Int]()
    var changes = [(range: Range<Int>, text: String, kind: Edit.Kind)]()
    for (i, token) in tokens.enumerated() {
      guard let tool = token.tool else { continue }
      let turn = seen[tool, default: 0]
      seen[tool] = turn + 1
      let known = Self.actions[tool] ?? []
      guard !known.contains(token.lower), !Self.risky.contains(token.lower),
        !tokens.contains(where: {
          $0.sentence == token.sentence && Self.destructive.contains($0.lower)
        })
      else { continue }
      // What the second transcript heard after the same mention of the same tool.
      let mentions = second.indices.filter { second[$0].tool != nil && second[$0].tool == tool }
      let other = mentions.indices.contains(turn) ? second[mentions[turn]].lower : nil
      guard let best = match(token, known: known) else { continue }
      let isConfirmed = other == fold(best)
      // The second transcript heard a different action: nobody knows which one it was.
      if let other, !isConfirmed, known.contains(other) || Self.risky.contains(other) { continue }
      let isWord =
        draft.lexicon.isGuarded(token.lower, inEnglish: english.contains(token.sentence))
        || draft.lexicon.isSpanish(token.lower) || draft.lexicon.isEnglish(token.lower)
      guard isConfirmed || !(isWord || onlyConfirmed || known.isEmpty) else { continue }
      changes.append((tokens[i].range, best, isConfirmed ? .fusion : .term))
    }
    for change in changes.reversed() {
      draft.replace(change.range, with: change.text, change.kind)
    }
  }

  /// The only action that sounds like the token. A second one above the threshold is a doubt.
  private func match(_ token: Token, known: [String]) -> String? {
    let key = Sound.key(token.fold)
    var candidates = (known + (known.isEmpty ? [] : Self.risky.sorted())).map(Term.init)
    let names = Set(candidates.map(\.text))
    candidates += terms.filter { $0.words.count == 1 && !names.contains($0.words[0]) }
    let hits = candidates.compactMap { term -> (term: Term, score: Double, need: Double)? in
      let isShort = min(key.count, term.keys.map(\.count).min() ?? 0) <= 4
      let score = term.resemblance(key)
      return (term, score, isShort ? Corrector.short : Corrector.threshold)
    }.sorted { $0.score > $1.score }
    guard let best = hits.first, best.score >= best.need else { return nil }
    if hits.count > 1 {
      let rival = hits[1]
      if rival.score >= rival.need || best.score - rival.score < Corrector.margin { return nil }
    }
    let text = best.term.text
    // A listed word that is not an action of this tool explains the sound, but not the command.
    guard known.isEmpty ? !Self.risky.contains(best.term.words[0]) : known.contains(text),
      best.score == 1 || !Sound.isInflection(token.fold, best.term.words[0]),
      !learned.isBlocked([token.fold], text)
    else { return nil }
    return text
  }
}
