import Contracts

/// Official spelling of well-known names: "chat gpt" is "ChatGPT". Words of the user always win.
struct Brands {
  let style: Style
  /// Spellings the user or the screen already chose, by their letters.
  private let owned: [String: String]
  private let learned: Learned

  init(words: [String], learned: Learned, style: Style) {
    self.style = style
    self.learned = learned
    owned = Dictionary(
      (learned.words + words).map { (Self.letters($0), $0) }, uniquingKeysWith: { a, _ in a })
  }

  /// How sure the words alone make it.
  private enum Kind {
    /// It has no other meaning.
    case always
    /// An ordinary phrase in English, so only outside English sentences.
    case spanish
    /// An ordinary word. The words around it must show that it is the product.
    case evidence
  }
  /// "docker", "python" and "swift" are missing on purpose: in lowercase they are commands.
  /// "Name: other forms". The name in lowercase is always one of them.
  private static let forms: [String: (name: String, kind: Kind)] = {
    var out = [String: (name: String, kind: Kind)]()
    func add(_ kind: Kind, _ text: String) {
      for entry in text.split(whereSeparator: { ",\n".contains($0) }) {
        let parts = entry.split(separator: ":")
        let name = parts[0].drop { $0 == " " }
        // A name can have a safe form and a doubtful one, as "LinkedIn" and "linked in".
        if !name.hasPrefix("=") { out[fold(name)] = (String(name), kind) }
        for form in parts.dropFirst().joined().split(separator: "|") {
          out[form.split(separator: " ").joined(separator: " ")] = (
            String(name.drop { $0 == "=" }), kind
          )
        }
      }
    }
    add(
      .always,
      """
      ChatGPT: chat gpt, OpenAI, Anthropic, Claude, Claude Code, Gemini, NVIDIA, DeepSeek
      GitHub: git hub, GitHub Copilot, GitHub Actions, GitLab: git lab, Bitbucket, Vercel, Netlify
      Supabase, Firebase, Cloudflare: cloud flare, Kubernetes, Redis, Postgres, PostgreSQL
      MySQL, SQLite, MongoDB: mongo db, GraphQL: graph ql, JavaScript: java script
      TypeScript: type script, Node.js: node js|nodejs, Next.js: nextjs, VS Code: vscode
      Visual Studio Code, Xcode, Homebrew, Hugging Face: huggingface, T3 Code, Raycast, DJI
      Wispr Flow: whisper flow|wisper flow, YouTube: you tube, WhatsApp: whats app|wasap|whatsap
      Instagram, Facebook, LinkedIn, TikTok: tik tok, Twitter, Reddit, Spotify, Netflix, Twitch
      Google, Google Drive, Google Docs, Google Sheets, Google Meet, Google Maps, Google Chrome
      Google Calendar, Gmail, Microsoft, Microsoft Teams, PowerPoint, OneDrive, Dropbox, PayPal
      Airbnb, HubSpot: hub spot, Salesforce, Shopify, WordPress, Jira, Trello, Zapier, Airtable
      Figma, Canva, Photoshop, Samsung, Huawei, Xiaomi, iPhone: i phone, iPhones
      iPad: i pad, iPads
      iCloud: i cloud, iMessage, iOS, iPadOS, watchOS, macOS: mac os
      MacBook: mac book, AirPods: air pods
      Apple Watch, Apple Intelligence, Apple Music
      """)
    add(
      .spanish,
      """
      =LinkedIn: linked in, =OpenAI: open ai, =Next.js: next js, =MySQL: my sql
      =Hugging Face: hugging face, =Dropbox: drop box, =Facebook: face book, =OneDrive: one drive
      =PowerPoint: power point, =WordPress: word press, =Airtable: air table, =DeepSeek: deep seek
      Midjourney: mid journey, Apple, Android, Chrome, Telegram, Discord, Stripe, Outlook, Perplexity
      Copilot, Obsidian, Tailwind, Storybook, Sentry, React, Rust
      """)
    add(.evidence, "Slack, Notion, Linear, Cursor, Granola, Zoom, Teams, Excel, Word, Drive")
    return out
  }()
  /// Also commands, which a terminal wants in lowercase.
  private static let commands: Set<String> = [
    "claude", "vercel", "netlify", "supabase", "firebase", "gemini",
  ]

  func apply(to draft: inout Draft) {
    let t = draft.tokens()
    let english = draft.englishSentences(t)
    var found = [(words: Range<Int>, name: String)]()
    var doubtful = [Int]()
    /// Words that are a product, whatever their capitals were.
    var products = Set<Int>()
    var i = 0
    while i < t.count {
      var size = 1
      for n in stride(from: min(3, t.count - i), to: 0, by: -1) {
        let window = t[i..<i + n]
        let heard = window.map(\.fold)
        guard let form = Self.forms[Self.phrase(heard)], draft.isRun(window),
          window.allSatisfy({ !$0.shielded || $0.isPlainName })
        else { continue }
        if form.kind == .evidence {
          if t[i].text == form.name, !t[i].startsSentence { products.insert(i) }
          if t[i].text == t[i].lower, isFree(heard, form.name) { doubtful.append(i) }
          break
        }
        if form.kind == .spanish, !draft.lexicon.ready || english.contains(t[i].sentence) {
          continue
        }
        // "Le pedí a Claude code review" is not about Claude Code.
        let next = i + n < t.count ? t[i + n].lower : ""
        if n > 1, next == "review" { continue }
        if form.name == "Google", next == "it" { continue }  // The verb.
        size = n
        products.formUnion(i..<i + n)
        if isFree(heard, form.name), !(style == .terminal && Self.commands.contains(heard.joined()))
        {
          found.append((i..<i + n, form.name))
        }
        break
      }
      i += size
    }
    if draft.lexicon.ready {
      // Twice, so that a series works in both directions: "linear, notion y GitHub".
      for i in doubtful + doubtful.reversed() where !products.contains(i) {
        if isProduct(i, t, products, isEnglish: english.contains(t[i].sentence), draft) {
          products.insert(i)
          found.append((i..<i + 1, Self.forms[t[i].fold]!.name))
        }
      }
    }
    for (words, name) in found.sorted(by: { $0.words.lowerBound > $1.words.lowerBound }) {
      draft.replace(
        t[words.lowerBound].range.lowerBound..<t[words.upperBound - 1].range.upperBound,
        with: name, .term)
    }
  }

  private func isFree(_ heard: [String], _ name: String) -> Bool {
    (owned[Self.letters(name)] ?? name) == name
      && !learned.isBlocked(heard, name)
  }
  private static func letters(_ name: String) -> String {
    fold(name).filter { $0.isLetter || $0.isNumber }
  }
  private static func phrase(_ words: [String]) -> String {
    String(words.joined(separator: " ").map { $0 == "-" ? " " : $0 })
  }

  // MARK: Evidence

  private static func set(_ text: String) -> Set<String> {
    Set(text.split(separator: " ").map(String.init))
  }
  private static let owners = set(
    """
    app aplicacion api canal mensaje mensajes hilo ticket tickets issue issues pagina workspace \
    integracion cuenta tablero documento reunion llamada enlace notas resumen transcripcion \
    extension conector
    """)
  private static let things: [String: Set<String>] = [
    "slack": set("channel channels message messages thread threads workspace dm bot"),
    "notion": set("page pages doc docs database workspace"),
    "linear": set("ticket tickets issue issues"), "zoom": set("call calls meeting meetings link"),
    "excel": set("file files sheet spreadsheet"), "word": set("document documents doc docs"),
  ]
  /// Words that rarely follow another product unless they are one too.
  private static let listed = set("slack notion linear cursor granola")
  private static let joiners = set("y e o and or")
  private static let uses = set("use uses using usa uso usar usamos usan conecta abre abrir")
  private static let leads = uses.union(joiners).union(set("en por desde a con in on with"))

  private func isProduct(
    _ i: Int, _ t: [Token], _ products: Set<Int>, isEnglish: Bool, _ draft: Draft
  ) -> Bool {
    let word = t[i].fold
    let previous = i > 0 && draft.isAdjacent(t[i - 1], t[i]) ? t[i - 1].fold : ""
    let next = i + 1 < t.count && draft.isAdjacent(t[i], t[i + 1]) ? t[i + 1].lower : ""
    if Self.listed.contains(word), next.isEmpty || Self.joiners.contains(next) {
      // "GitHub, notion y slack".
      let before = Self.joiners.contains(previous) ? i - 2 : i - 1
      let after = Self.joiners.contains(next) ? i + 2 : i + 1
      if products.contains(before),
        previous.isEmpty ? draft.gap(t[i - 1], t[i]) == ", " : before != i - 1
          && draft.isAdjacent(t[before], t[i - 1])
      {
        return true
      }
      if products.contains(after), previous.isEmpty || Self.leads.contains(previous),
        next.isEmpty ? draft.gap(t[i], t[i + 1]) == ", " : draft.isAdjacent(t[i + 1], t[after])
      {
        return true
      }
    }
    if word != "granola", Self.listed.contains(word), next.isEmpty, Self.uses.contains(previous) {
      return true
    }
    if isEnglish {
      return Self.things[word]?.contains(next) == true
        || next.isEmpty && ["slack": ["on", "in", "via", "over"], "notion": ["in", "on"],
          "zoom": ["on", "over", "via"], "linear": ["in"]][word]?.contains(previous) == true
    }
    // "en linear regression" is an English term inside a Spanish sentence.
    guard next.isEmpty || Words.spanishCommon.contains(next) || draft.lexicon.isSpanish(next) else {
      return Self.things[word]?.contains(next) == true
    }
    if ["app", "api"].contains(previous) { return true }
    if previous == "de", i > 1, Self.owners.contains(t[i - 2].fold) { return true }
    // "Los iconos de ChatGPT y de slack".
    if previous == "de", i > 2, Self.joiners.contains(t[i - 2].fold), products.contains(i - 3) {
      return true
    }
    // "en granola con yogur" may be breakfast.
    if word == "granola" { return false }
    return ["en", "por", "desde"].contains(previous)
      || previous == "a" && ["slack", "notion", "linear", "excel", "teams"].contains(word)
  }
}
