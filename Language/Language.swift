import Contracts

public struct Literal: TextEngine {
  public init() {}
  public func words(_ context: Context, vocabulary: [String], app: String) -> [String] { [] }
  public func interpret(
    _ speech: Transcript, context: Context, words: [String], app: String, preferences: Preferences
  ) -> Intent { .text(speech.plain) }
}
