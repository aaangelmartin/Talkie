import AppKit
import Contracts
import SwiftUI

/// Everything the user sees: the menu bar icon, its panel, the pill and the windows. The host owns
/// the workspace and answers its actions; nothing here touches devices, files or the network.
@MainActor public final class Console: NSObject {
  public let workspace: Workspace
  public let strings: Localization
  private var item: NSStatusItem?
  private var pill: PillController?
  private var menu: Floating?
  private var outside: Any?
  private let windows: Windows
  private let place = Place()
  private var watch: Watch?
  /// Bring permissions, names and words up to date before a window shows them.
  public var prepare: () -> Void = {}
  /// True while something shows live permissions, so the host can look at them more often.
  public var isWatched: Bool { windows.isAnyOpen || menu != nil }

  public init(_ workspace: Workspace = Workspace(), strings: Localization = Localization()) {
    self.workspace = workspace
    self.strings = strings
    windows = Windows(strings)
    super.init()
    windows.closed = { [weak self] kind in
      guard let self else { return }
      if kind == .guide {
        workspace.perform(.practice(false))
        workspace.practice = nil
      }
      if kind == .settings || kind == .guide { workspace.perform(.test(false)) }
      if !windows.isAnyOpen {
        NSApp.hide(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
          if self?.windows.isAnyOpen == false { self?.release() }
        }
      }
    }
  }
  /// Put the icon in the menu bar and start listening to the workspace.
  public func start() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.target = self
    item.button?.action = #selector(clicked)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    self.item = item
    let pill = PillController(workspace, strings)
    pill.openHistory = { [weak self] in self?.showHistory() }
    pill.openMenu = { [weak self] in self?.openMenu(keyboard: false) }
    self.pill = pill
    watch = Watch { [weak self] in
      guard let self else { return }
      _ = (StatusIcon.state(workspace), strings.language)
    } change: { [weak self] in self?.refresh() }
    refresh()
  }
  private var shown: StatusIcon?
  private func refresh() {
    let state = StatusIcon.state(workspace)
    let label = "Talkie, " + strings.text(state.key)
    if shown != state { item?.button?.image = state.image() }
    shown = state
    item?.button?.toolTip = label
    item?.button?.setAccessibilityLabel(label)
    windows.rename(.settings, strings.text("settings"))
    windows.rename(.history, strings.text("history"))
    windows.rename(.about, strings.text("about"))
  }

  @objc private func clicked() {
    let event = NSApp.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true { return extras() }
    if menu != nil { return closeMenu() }
    openMenu(keyboard: event?.type != .leftMouseUp)
  }
  /// What does not fit the walkie stays one right click away.
  private func extras() {
    let list = NSMenu()
    let entries: [(String, Selector, String)] = [
      (strings.text("history"), #selector(showHistory), ""), (strings.text("guide"), #selector(showGuide), ""),
      (strings.text("about"), #selector(showAboutSection), ""), (strings.text("quit"), #selector(quit), "q"),
    ]
    for (title, action, key) in entries {
      if key == "q" { list.addItem(.separator()) }
      list.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
    }
    guard let button = item?.button else { return }
    list.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 6), in: button)
  }
  @objc private func quit() { NSApp.terminate(nil) }

  private var routes: Routes {
    Routes(
      settings: { [weak self] in self?.showSettings($0) }, history: { [weak self] in self?.showHistory() },
      guide: { [weak self] in self?.showGuide() }, about: { [weak self] in self?.showAbout() },
      close: { [weak self] in if self?.menu?.panel.isKeyWindow == true { self?.closeMenu() } })
  }
  /// With the mouse the panel never takes focus, so "Talk" still writes where the cursor was.
  /// From the keyboard or VoiceOver it does, and "Talk" closes it first.
  private func openMenu(keyboard: Bool) {
    guard menu == nil, let button = item?.button, let bar = button.window else { return }
    prepare()
    let view = Hosting(rootView: Comfortable { MenuView(workspace: workspace, strings: strings, routes: routes) })
    view.sizingOptions = [.intrinsicContentSize]
    let floating = Floating(view, finish: .body, radius: Radius.window, level: .popUpMenu)
    floating.panel.takesKeys = true
    floating.panel.becomesKeyOnlyIfNeeded = !keyboard
    floating.panel.cancel = { [weak self] in self?.closeMenu() }
    floating.panel.setAccessibilityLabel("Talkie")
    menu = floating
    placeMenu(under: bar)
    floating.show(sliding: -6, still: prefersStillness)
    if keyboard || NSWorkspace.shared.isVoiceOverEnabled { floating.panel.makeKey() }
    menuWatch = Watch { [weak self] in
      guard let w = self?.workspace else { return }
      _ = (w.capture, w.queued, w.delivery, w.devices, w.history.count, w.recovered.count, self?.strings.language)
    } change: { [weak self] in
      guard let self, menu != nil, let bar = self.item?.button?.window else { return }
      menu?.panel.contentView?.layoutSubtreeIfNeeded()
      placeMenu(under: bar)
    }
    outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
      MainActor.assumeIsolated { self?.closeMenu() }
    }
  }
  private var menuWatch: Watch?
  private func placeMenu(under bar: NSWindow) {
    let area = bar.screen?.visibleFrame ?? .zero
    menu?.layout { size in
      let x = min(max(bar.frame.midX - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
      return CGPoint(x: x.rounded(), y: bar.frame.minY - size.height - 6)
    }
  }
  private func closeMenu() {
    menuWatch?.stop()
    menuWatch = nil
    outside.map(NSEvent.removeMonitor)
    outside = nil
    menu?.hide(still: prefersStillness)
    menu = nil
  }

  public func showSettings(_ section: Section = .talk) {
    closeMenu()
    prepare()
    place.section = section
    windows.show(
      .settings, title: strings.text("settings"), size: NSSize(width: 700, height: 476), resizes: true,
      SettingsView(workspace: workspace, strings: strings, routes: routes, place: place))
  }
  @objc public func showHistory() {
    closeMenu()
    prepare()
    windows.show(
      .history, title: strings.text("history"), size: NSSize(width: 560, height: 480), resizes: true,
      HistoryView(workspace: workspace, strings: strings))
  }
  @objc public func showGuide() {
    closeMenu()
    prepare()
    windows.show(
      .guide, title: "Talkie", size: NSSize(width: 520, height: 577),
      GuideView(workspace, strings) { [weak self] in
        self?.workspace.perform(.onboarded)
        self?.windows.close(.guide)
      })
  }
  @objc private func showAboutSection() { showSettings(.about) }
  @objc public func showAbout() {
    closeMenu()
    windows.show(.about, title: strings.text("about"), size: NSSize(width: 520, height: 480), AboutView(strings))
  }

  /// Give back what the windows used once the last one has gone.
  private func release() {
    Tile.release()
    malloc_zone_pressure_relief(nil, 0)
  }
  /// Draw every window off screen once and release it, to measure what stays behind.
  public func rehearse() {
    for view in [
      AnyView(MenuView(workspace: workspace, strings: strings, routes: routes)),
      AnyView(SettingsView(workspace: workspace, strings: strings, routes: routes, place: place).frame(width: 700, height: 476)),
      AnyView(HistoryView(workspace: workspace, strings: strings).frame(width: 560, height: 480)),
      AnyView(GuideView(workspace, strings) {}.frame(height: 577)), AnyView(AboutView(strings).frame(width: 520, height: 480)),
    ] { _ = Gallery.draw(view, composes: false) }
    release()
  }
}
