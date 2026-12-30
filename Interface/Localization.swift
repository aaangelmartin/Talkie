import Contracts
import Foundation
import Observation

@MainActor @Observable public final class Localization {
  public private(set) var language: InterfaceLanguage
  @ObservationIgnored private let root: URL
  private var values = [String: String]()
  @ObservationIgnored public var onChange: (@MainActor () -> Void)?
  public init(_ language: InterfaceLanguage = .english, root: URL = Bundle.main.resourceURL!) {
    self.root = root
    self.language = language
    select(language)
  }
  /// The language on screen, also when it follows the system.
  public var code: String {
    language == .system
      ? (Bundle.preferredLocalizations(from: ["en", "es"]).first ?? "en") : language.rawValue
  }
  public func select(_ language: InterfaceLanguage) {
    self.language = language
    let url = root.appendingPathComponent(code + ".lproj/Localizable.strings")
    do {
      values =
        try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        as? [String: String] ?? [:]
    } catch { values = [:] }
    onChange?()
  }
  public func text(_ key: String) -> String { values[key] ?? key }
  /// Replaces %@ with each value in order.
  func text(_ key: String, _ parts: String...) -> String {
    parts.reduce(text(key)) { text, part in
      guard let hole = text.range(of: "%@") else { return text }
      return text.replacingCharacters(in: hole, with: part)
    }
  }
  func count(_ key: String, _ count: Int) -> String {
    text(count == 1 ? key + ".one" : key + ".many", String(count))
  }
  func ago(_ date: Date, now: Date = Date()) -> String {
    let minutes = Int(now.timeIntervalSince(date) / 60)
    let calendar = Calendar.current
    if minutes < 1 { return text("ago.now") }
    if minutes < 60 { return text("ago.minutes", String(minutes)) }
    if minutes < 60 * 12 || calendar.isDate(date, inSameDayAs: now) { return text("ago.hours", String(minutes / 60)) }
    if let before = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: before) {
      return text("ago.yesterday")
    }
    return date.formatted(
      Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: code)))
  }
}
