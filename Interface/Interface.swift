import AVFoundation
import AppKit

@MainActor public final class Menu: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let status = NSMenuItem()
  public override init() {
    super.init()
    let menu = NSMenu()
    menu.addItem(status)
    let permissions = menu.addItem(
      withTitle: NSLocalizedString("permissions", comment: ""), action: #selector(request),
      keyEquivalent: "")
    permissions.target = self
    menu.addItem(
      withTitle: NSLocalizedString("quit", comment: ""),
      action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    show("ready")
  }
  public func show(_ key: String) {
    status.title = NSLocalizedString(key, comment: "")
    item.button?.title = key == "recording" ? "🔴" : (key == "ready" ? "🎙" : "🎙!")
    item.button?.toolTip = status.title
  }
  @objc private func request() {
    AVCaptureDevice.requestAccess(for: .audio) { _ in }
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }
}
