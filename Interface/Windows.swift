import AppKit
import Contracts
import SwiftUI

/// The dark buttons of the design. The native ones sit on top, invisible, and do the work, so
/// clicks, shortcuts and VoiceOver stay those of macOS.
struct WindowButtons: View {
  /// Windows of a fixed size keep the third one dark, like macOS.
  var zooms = false
  @State private var hovered = false
  @Environment(\.appearsActive) private var active
  var body: some View {
    HStack(spacing: 8) {
      light("xmark", .talk)
      light("minus", .ink)
      light("plus", zooms ? .ink : nil)
    }
    .onContinuousHover { phase in if case .active = phase { hovered = true } else { hovered = false } }
    .accessibilityHidden(true)
  }
  private func light(_ name: String, _ tint: Tint?) -> some View {
    let lit = tint.flatMap { active || hovered ? $0 : nil }
    return Color.clear.frame(width: 12, height: 12).skin(.windowButton, .capsule)
      .overlay { if let lit { Capsule().fill(lit.color) } }
      .overlay {
        if hovered, tint != nil {
          Image(systemName: name).font(.system(size: 7, weight: .bold)).foregroundStyle(Tint.glass.color.opacity(0.75))
        }
      }
  }
}

/// A native titled window whose drawing is entirely the design's.
final class CaseWindow: NSWindow {
  init<Content: View>(_ content: Content, size: NSSize, resizes: Bool) {
    var mask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
    if resizes { mask.insert(.resizable) }
    super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: mask, backing: .buffered, defer: true)
    isReleasedWhenClosed = false
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isOpaque = false
    backgroundColor = .clear
    // Said out loud: by default macOS lets clicks through wherever it finds a clear window thin.
    ignoresMouseEvents = false
    appearance = NSAppearance(named: .darkAqua)
    isMovableByWindowBackground = true
    tabbingMode = .disallowed
    collectionBehavior = [.fullScreenNone, .moveToActiveSpace]
    let view = Hosting(rootView: Comfortable { content }.ignoresSafeArea())
    view.sizingOptions = []
    let stage = NSView(frame: NSRect(origin: .zero, size: size))
    view.frame = stage.bounds
    view.autoresizingMask = [.width, .height]
    stage.addSubview(view)
    // AppKit keeps moving the buttons of its title bar, so hide those and use its loose ones.
    for (i, kind) in [ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
      standardWindowButton(kind)?.isHidden = true
      guard let button = NSWindow.standardWindowButton(kind, for: mask) else { continue }
      // Invisible, but not zero: AppKit ignores a press on a fully transparent button.
      button.alphaValue = 0.011
      button.target = self
      button.action = [#selector(performClose), #selector(performMiniaturize), #selector(performZoom)][i]
      button.isEnabled = kind != .zoomButton || resizes
      let half = button.frame.size
      button.setFrameOrigin(NSPoint(
        x: 22 + CGFloat(i) * 20 - half.width / 2, y: size.height - 22 - half.height / 2))
      button.autoresizingMask = [.minYMargin]
      buttons.append(button)
      stage.addSubview(button)
    }
    contentView = stage
    contentMinSize = size
    contentMaxSize = NSSize(width: size.width, height: resizes ? 1200 : size.height)
    setContentSize(size)
  }
  // The standard versions press the buttons of the hidden title bar, which do nothing.
  override func performClose(_ sender: Any?) { close() }
  override func performMiniaturize(_ sender: Any?) { miniaturize(sender) }
  override func performZoom(_ sender: Any?) { zoom(sender) }
  /// Native close, minimize and zoom, in that order.
  private(set) var buttons = [NSButton]()
  override var canBecomeKey: Bool { true }
}

/// Creates each window on demand and lets go of it, with its views and images, when it closes.
@MainActor final class Windows: NSObject, NSWindowDelegate {
  enum Kind: Hashable { case settings, history, guide, about }
  private var open = [Kind: NSWindow]()
  var closed: (Kind) -> Void = { _ in }
  private let strings: Localization
  init(_ strings: Localization) { self.strings = strings }
  var isAnyOpen: Bool { !open.isEmpty }
  func show<Content: View>(
    _ kind: Kind, title: String, size: NSSize, resizes: Bool = false, _ content: Content
  ) {
    MainMenu.install(strings)
    if open[kind] == nil {
      let window = CaseWindow(content, size: size, resizes: resizes)
      window.title = title
      window.delegate = self
      window.center()
      open[kind] = window
    }
    // While a window is open Talkie is in the Dock and in ⌘Tab, so it can be found again.
    NSApp.setActivationPolicy(.regular)
    NSApp.activate()
    open[kind]?.makeKeyAndOrderFront(nil)
    open[kind]?.orderFrontRegardless()
  }
  func close(_ kind: Kind) { open[kind]?.close() }
  func rename(_ kind: Kind, _ title: String) { open[kind]?.title = title }
  func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow,
      let kind = open.first(where: { $0.value === window })?.key else { return }
    open[kind] = nil
    if open.isEmpty { NSApp.setActivationPolicy(.accessory) }
    closed(kind)
    // Let the closing event finish before the views go.
    DispatchQueue.main.async { window.contentView = nil }
  }
}

/// Accessory apps have no menu bar, but its shortcuts still have to work inside the windows.
@MainActor enum MainMenu {
  static func install(_ strings: Localization) {
    let bar = NSMenu()
    func add(_ title: String, _ items: [(String, Selector, String)]) {
      let menu = NSMenu(title: title)
      for (title, action, key) in items { menu.addItem(withTitle: title, action: action, keyEquivalent: key) }
      let holder = NSMenuItem()
      holder.submenu = menu
      bar.addItem(holder)
    }
    add("Talkie", [(strings.text("quit"), #selector(NSApplication.terminate(_:)), "q")])
    add(strings.text("menu.edit"), [
      (strings.text("menu.undo"), Selector(("undo:")), "z"), (strings.text("menu.redo"), Selector(("redo:")), "Z"),
      (strings.text("menu.cut"), #selector(NSText.cut(_:)), "x"), (strings.text("menu.copy"), #selector(NSText.copy(_:)), "c"),
      (strings.text("menu.paste"), #selector(NSText.paste(_:)), "v"), (strings.text("menu.selectAll"), #selector(NSText.selectAll(_:)), "a"),
    ])
    add(strings.text("menu.window"), [
      (strings.text("menu.close"), #selector(NSWindow.performClose(_:)), "w"),
      (strings.text("menu.minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
    ])
    NSApp.mainMenu = bar
  }
}

struct AboutView: View {
  let strings: Localization
  @State private var notice: String
  @State private var icon: NSImage?
  init(_ strings: Localization) {
    self.strings = strings
    let read = { (name: String) in
      (try? String(contentsOf: Brand.resources.appendingPathComponent(name), encoding: .utf8)) ?? ""
    }
    _notice = State(initialValue: read("NOTICE") + "\n\n" + read("OFL.txt"))
    _icon = State(initialValue: NSImage(contentsOf: Brand.resources.appendingPathComponent("Talkie.icns")))
  }
  var body: some View {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    Shell {
      WindowButtons()
    } title: {
      Text(strings.text("about"))
    } trailing: {
      EmptyView()
    } content: {
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: 18) {
          if let icon { Image(nsImage: icon).resizable().frame(width: 96, height: 96).accessibilityHidden(true) }
          VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Talkie").type(.wordmark)
            Text(strings.text("guide.title.1") + " · " + strings.text("version", version)).type(.body).soft()
          }
        }
        .padding(.horizontal, 10)
        Text(strings.text("about.object")).type(.body).soft().fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 10)
        ScrollView {
          Text(verbatim: notice).type(.caption).soft().textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        }
        .clipShape(Corner(Radius.inset)).skin(.screen, Corner(Radius.inset))
        .accessibilityLabel(strings.text("about.credits"))
      }
      .padding(14)
    }
  }
}
