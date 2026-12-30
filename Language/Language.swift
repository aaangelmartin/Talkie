import Contracts

/// Returns the plain transcript untouched. Kept as the safe fallback.
public struct Literal: TextEngine {
  public init() {}
  public func words(_ context: Context, vocabulary: [String], app: String) -> [String] { [] }
  public func interpret(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Intent { .text(speech.plain) }
}

/// Turns the raw transcripts into the final text. Pure and synchronous: same input, same output.
public struct Engine: TextEngine {
  public struct Output: Sendable, Equatable {
    public let intent: Intent
    /// The text with every change listed, so each one can be undone on its own.
    public let revision: Revision
  }
  let learned: Learned
  let lexicon: Lexicon
  /// Show it when it is not `ready`: words are then barely corrected.
  public var status: Lexicon.Status { lexicon.status }

  /// Create a new engine whenever `learned` changes. The first one loads the word lists of macOS,
  /// about 35 ms, so create it when the app starts.
  public init(learned: Learned = Learned(), lexicon: Lexicon? = nil) {
    self.learned = learned
    self.lexicon = lexicon ?? .system
  }

  public func words(_ context: Context, vocabulary: [String], app: String) -> [String] {
    Selection(lexicon: lexicon).words(context, vocabulary: vocabulary, app: app)
  }

  public func interpret(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Intent {
    process(speech, context: context, words: words, app: app, preferences: preferences).intent
  }

  public func updated(with corrections: [Correction]) -> any TextEngine {
    Engine(learned: Learned(corrections, lexicon: lexicon), lexicon: lexicon)
  }
  public func analyze(_ speech: Transcript, context: Context, words: [String], app: String,
    preferences: Preferences) -> (Intent, [Edit]) {
    let output = process(speech, context: context, words: words, app: app, preferences: preferences)
    return (output.intent, output.revision.edits)
  }
  public func process(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Output {
    var draft = Draft(speech.plain, lexicon: lexicon)
    let style = Style(preferences.styles[app], app: app)
    let literal = preferences.literal || style == .literal
    let terms = words.map(Term.init).filter { !$0.words.isEmpty }
    if !literal {
      if let command = Command.parse(draft) {
        return Output(intent: command, revision: draft.revision)
      }
      if let snippet = Command.snippet(draft, preferences.snippets) {
        draft.replace(0..<draft.chars.count, with: snippet, .snippet)
        return Output(intent: .text(draft.text), revision: draft.revision)
      }
    }
    if let biased = speech.biased {
      Fusion(terms: terms, learned: learned).apply(biased, to: &draft)
    }
    Tools(terms: terms, learned: learned)
      .apply(biased: speech.biased, onlyConfirmed: literal, to: &draft)
    if !literal {
      if !context.selection.isEmpty, Command.isRewrite(draft) {
        return Output(intent: .rewrite(draft.text), revision: draft.revision)
      }
      Corrector(terms: terms, learned: learned).apply(to: &draft)
      Brands(words: words, learned: learned, style: style).apply(to: &draft)
      Cleanup(symbols: Cleanup.symbols(words: words, context: context), style: style)
        .apply(to: &draft)
    }
    return Output(intent: .text(draft.text), revision: draft.revision)
  }
}

/// Values accepted in `Preferences.styles`, keyed by bundle identifier.
public enum Style: String, Sendable, CaseIterable {
  case standard, casual, terminal, literal

  init(_ name: String?, app: String) {
    self = name.flatMap(Style.init(rawValue:)) ?? (Apps.isTerminal(app) ? .terminal : .standard)
  }
}

enum Apps {
  static func isTerminal(_ app: String) -> Bool {
    let id = app.lowercased()
    return ["terminal", "iterm", "ghostty", "warp", "kitty", "alacritty", "wezterm"]
      .contains { id.contains($0) }
  }
  static func isCoding(_ app: String) -> Bool {
    let id = app.lowercased()
    return isTerminal(app)
      || [
        "vscode", "vscodium", "todesktop", "cursor", "dev.zed", "xcode", "jetbrains", "sublime",
        "claude", "codex", "github", "neovide", "macvim", "windsurf",
      ].contains { id.contains($0) }
  }
}
