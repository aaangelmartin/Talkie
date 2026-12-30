import AppKit

// Isolated manual fixture. Never forwards input, submits forms or stores field contents.
@MainActor final class FixtureEditor: NSTextView {
  var pastes = 0, returns = 0
  var report: (() -> Void)?
  override func paste(_ sender: Any?) {
    pastes += 1
    super.paste(sender)
    report?()
  }
  override func keyDown(with event: NSEvent) {
    if [36, 76].contains(event.keyCode) {
      returns += 1
      report?()
      return
    }
    super.keyDown(with: event)
  }
}

@main @MainActor final class PasteTarget: NSObject, NSApplicationDelegate {
  private var window: NSWindow!
  static func main() {
    let owner = PasteTarget()
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.delegate = owner
    withExtendedLifetime(owner) { app.run() }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 580, height: 350), styleMask: [.titled, .closable],
      backing: .buffered, defer: false)
    window.title = "Talkie · PasteTarget"
    for index in 0...1 {
      let y = CGFloat(210 - index * 125)
      let label = NSTextField(labelWithString: "")
      label.frame = NSRect(x: 20, y: y + 93, width: 540, height: 24)
      let editor = FixtureEditor(frame: NSRect(x: 20, y: y, width: 540, height: 90))
      editor.isRichText = false
      editor.setAccessibilityIdentifier("editor-\(index)")
      editor.report = { [weak editor] in
        guard let editor else { return }
        label.stringValue = "\(index+1)     ⌘V × \(editor.pastes)     ↩ × \(editor.returns)"
      }
      editor.report?()
      window.contentView?.addSubview(label)
      window.contentView?.addSubview(editor)
      if index == 0 { window.initialFirstResponder = editor }
    }
    let secure = NSSecureTextField(frame: NSRect(x: 20, y: 25, width: 540, height: 30))
    secure.placeholderString = "🔒"
    secure.setAccessibilityIdentifier("secure")
    window.contentView?.addSubview(secure)
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
