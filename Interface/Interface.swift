import AVFoundation
import AppKit
import Contracts

@MainActor public final class Menu: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let status = NSMenuItem(), permissions = NSMenuItem(), quit = NSMenuItem(),
    languages = NSMenuItem()
  public let workspace: Workspace
  private let retry = NSMenuItem()
  private var controls = [String: NSMenuItem]()
  private let preview = NSMenuItem()
  public func render() {
    controls["sounds"]?.state = workspace.preferences.sounds ? .on : .off
    controls["login"]?.state = workspace.preferences.openAtLogin ? .on : .off
    preview.isHidden = workspace.proposal == nil
    preview.title = workspace.proposal?.replacement ?? ""
    controls["copy"]?.isHidden = workspace.proposal?.copyOnly != true
    controls["accept"]?.isHidden = workspace.proposal?.copyOnly != false
    controls["discard"]?.isHidden = workspace.proposal == nil
    let download = controls["download"]
    download?.isHidden = false
    download?.isEnabled = true
    download?.title = strings.text("download")
    switch workspace.devices.model {
    case .missing, .failed: break
    case .downloading(let received, let total):
      download?.title = strings.text("pause") + " · " + String(100 * received / max(1,total ?? 1)) + "%"
    case .verifying:
      download?.title = strings.text("verifying")
      download?.isEnabled = false
    default: download?.isHidden = true
    }
  }
  @objc private func act(_ sender: NSMenuItem) {
    switch sender.representedObject as? String {
    case "sounds": workspace.perform(.sounds(!workspace.preferences.sounds))
    case "login": workspace.perform(.login(!workspace.preferences.openAtLogin))
    case "copy": workspace.perform(.copy)
    case "accept": workspace.perform(.accept)
    case "discard": workspace.perform(.discard)
    case "download":
      if case .downloading = workspace.devices.model { workspace.perform(.pause) }
      else { workspace.perform(.download) }
    default: break
    }
  }
  public var retryLanguage: (() -> Void)?
  public var languageLimited = false { didSet { refresh() } }
  public var shortcutUnavailable = false { didSet { show(statusKey) } }
  public var connected = false { didSet { show(statusKey) } }
  private var statusKey = "ready"
  public let strings = Localization()
  public var choose: ((InterfaceLanguage) -> Void)?
  public init(workspace: Workspace = Workspace()) {
    self.workspace = workspace
    super.init()
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.addItem(status)
    menu.addItem(preview)
    for key in ["accept", "discard", "copy", "download", "sounds", "login"] {
      let control = menu.addItem(withTitle: "", action: #selector(act(_:)), keyEquivalent: "")
      control.target = self
      control.representedObject = key
      controls[key] = control
    }
    for entry in [retry, permissions, languages, quit] { menu.addItem(entry) }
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
    for (key, control) in controls { control.title = strings.text(key) }
    render()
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
    workspace.status = key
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
