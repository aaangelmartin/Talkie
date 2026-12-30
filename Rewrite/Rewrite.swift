import Contracts

public enum RewriteError: Error { case unavailable }
public struct Unavailable: Rewriter {
  public init() {}
  public func rewrite(selection: String, instruction: String) async throws -> String {
    throw RewriteError.unavailable
  }
}
