import AVFoundation
import AppKit
import Contracts

@MainActor public final class Menu: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let status = NSMenuItem(), permissions = NSMenuItem(), quit = NSMenuItem(),
    languages = NSMenuItem()
  private let retry = NSMenuItem()
  public var retryLanguage: (() -> Void)?
  public var languageLimited = false { didSet { refresh() } }
  public var shortcutUnavailable = false { didSet { show(statusKey) } }
  public var connected = false { didSet { show(statusKey) } }
  private var statusKey = "ready"
  public let strings = Localization()
  public var choose: ((InterfaceLanguage) -> Void)?
  public override init() {
    super.init()
    let menu = NSMenu()
    for entry in [status, retry, permissions, languages, quit] { menu.addItem(entry) }
    retry.action = #selector(reloadLists)
    retry.target = self
    permissions.action = #selector(request)
    permissions.target = self
    quit.action = #selector(NSApplication.terminate(_:))
    quit.keyEquivalent = "q"
    item.menu = menu
    strings.onChange = { [weak self] in self?.refresh() }
    refresh()
  }
  @objc private func reloadLists() { retryLanguage?() }
  private func refresh() {
    retry.title = strings.text("language.retry")
    retry.isHidden = !languageLimited
    permissions.title = strings.text("permissions")
    quit.title = strings.text("quit")
    languages.title = strings.text("language")
    let submenu = NSMenu()
    for language in InterfaceLanguage.allCases {
      let entry = submenu.addItem(
        withTitle: strings.text("language." + language.rawValue),
        action: #selector(selectLanguage(_:)), keyEquivalent: "")
      entry.target = self
      entry.representedObject = language.rawValue
      entry.state = strings.language == language ? .on : .off
    }
    languages.submenu = submenu
    show(statusKey)
  }
  @objc private func selectLanguage(_ sender: NSMenuItem) {
    guard let code = sender.representedObject as? String,
      let language = InterfaceLanguage(rawValue: code)
    else { return }
    choose?(language)
  }
  public func show(_ key: String) {
    statusKey = key
    status.title = strings.text(key)
    if languageLimited { status.title += " · " + strings.text("language.limited") }
    if shortcutUnavailable { status.title += " · " + strings.text("shortcutUnavailable") }
    item.button?.title =
      key == "recording" ? "🔴" : (key == "ready" ? (connected ? "🔵" : "🟢") : "🎙!")
    item.button?.toolTip = status.title
  }
  @objc private func request() {
    AVCaptureDevice.requestAccess(for: .audio) { _ in }
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }
}
