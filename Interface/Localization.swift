import Contracts
import Foundation

@MainActor public final class Localization {
  public private(set) var language: InterfaceLanguage
  private let root: URL
  private var values = [String: String]()
  public var onChange: (@MainActor () -> Void)?
  public init(_ language: InterfaceLanguage = .english, root: URL = Bundle.main.resourceURL!) {
    self.root = root
    self.language = language
    select(language)
  }
  public func select(_ language: InterfaceLanguage) {
    self.language = language
    let code =
      language == .system
      ? (Bundle.preferredLocalizations(from: ["en", "es"]).first ?? "en") : language.rawValue
    let url = root.appendingPathComponent(code + ".lproj/Localizable.strings")
    do {
      values =
        try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        as? [String: String] ?? [:]
    } catch { values = [:] }
    onChange?()
  }
  public func text(_ key: String) -> String { values[key] ?? key }
}
