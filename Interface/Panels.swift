import AppKit
import Contracts
import SwiftUI

/// Calls back on the main actor every time something read inside `read` changes.
@MainActor final class Watch {
  private let read: () -> Void, change: () -> Void
  private var pending = false, stopped = false
  init(_ read: @escaping () -> Void, change: @escaping () -> Void) {
    self.read = read
    self.change = change
    arm()
  }
  private func arm() {
    withObservationTracking(read) { [weak self] in
      Task { @MainActor in
        guard let self, !self.stopped else { return }
        self.arm()
        self.change()
      }
    }
  }
  func stop() { stopped = true }
}

/// Clicks work at once, without activating the app first.
final class Hosting<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A panel that floats over other apps. Its shadow lives in a second window that ignores the mouse,
/// so a click next to the pill still reaches the app below.
@MainActor final class Floating {
  final class Panel: NSPanel {
    var takesKeys = false
    var cancel: (() -> Void)?
    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { cancel?() }
  }
  static let margin: CGFloat = 72
  let panel: Panel
  private let shadow: Panel
  private let content: NSView
  init(_ content: NSView, finish: Finish, radius: CGFloat, level: NSWindow.Level) {
    self.content = content
    func make() -> Panel {
      let panel = Panel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
      panel.isReleasedWhenClosed = false
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.hasShadow = false
      panel.level = level
      panel.hidesOnDeactivate = false
      panel.canHide = false
      panel.isExcludedFromWindowsMenu = true
      panel.animationBehavior = .none
      panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
      panel.alphaValue = 0
      return panel
    }
    panel = make()
    shadow = make()
    panel.ignoresMouseEvents = false
    shadow.ignoresMouseEvents = true
    shadow.setAccessibilityElement(false)
    shadow.contentView = NSHostingView(rootView:
      Comfortable { Skin(finish: finish.halo, shape: Corner(radius), floats: true).padding(Self.margin) })
    panel.contentView = content
  }
  var isVisible: Bool { panel.isVisible }
  /// Move so that `place` receives the size of the content and returns its origin.
  func layout(_ place: (CGSize) -> CGPoint) {
    let size = content.fittingSize
    let frame = CGRect(origin: place(size), size: size)
    panel.setFrame(frame, display: true)
    shadow.setFrame(frame.insetBy(dx: -Self.margin, dy: -Self.margin), display: true)
  }
  /// Order in without activating the app. The slide disappears with Reduce Motion.
  func show(sliding: CGFloat, still: Bool) {
    let frames = [shadow, panel].map(\.frame)
    shadow.orderFrontRegardless()
    panel.orderFrontRegardless()
    guard !still else {
      for window in [shadow, panel] { window.alphaValue = 1 }
      return
    }
    // Seen at once: only the last few points of the way are animated.
    for (window, frame) in zip([shadow, panel], frames) {
      window.alphaValue = 1
      window.setFrameOrigin(NSPoint(x: frame.minX, y: frame.minY - sliding))
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Time.swap
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      for (window, frame) in zip([shadow, panel], frames) {
        window.animator().setFrame(frame, display: true)
      }
    }
  }
  func hide(still: Bool) {
    let windows = [shadow, panel]
    let close: @MainActor @Sendable () -> Void = {
      for window in windows {
        window.orderOut(nil)
        window.contentView = nil
        window.close()
      }
    }
    guard !still else { return close() }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Time.show
      for window in windows { window.animator().alphaValue = 0 }
    } completionHandler: { MainActor.assumeIsolated { close() } }
  }
}

@MainActor var prefersStillness: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// Shows the pill while there is something to say and releases it afterwards.
@MainActor final class PillController {
  private let workspace: Workspace
  private let strings: Localization
  private var floating: Floating?
  private var watch: Watch?
  private var leaving: Task<Void, Never>?
  private var spoken = ""
  private let model = Shown()
  var openHistory: () -> Void = {}
  var openMenu: () -> Void = {}

  @Observable final class Shown {
    var state: PillState?
    var proposal: Proposal?
  }
  private struct Root: View {
    let shown: Shown
    let workspace: Workspace
    let strings: Localization
    let answer: () -> Void
    let resized: () -> Void
    var body: some View {
      Comfortable {
        if let proposal = shown.proposal {
          ProposalView(proposal: proposal, workspace: workspace, strings: strings)
        } else if let state = shown.state {
          PillView(state: state, workspace: workspace, strings: strings, answer: answer)
        }
      }
      .fixedSize()
      .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in resized() }
    }
  }
  init(_ workspace: Workspace, _ strings: Localization) {
    self.workspace = workspace
    self.strings = strings
    // Level and time are not read here: they redraw inside the pill without moving it.
    watch = Watch { [weak self] in
      _ = PillState(workspace)
      _ = (workspace.proposal, workspace.practising, workspace.notice, strings.language)
      _ = self
    } change: { [weak self] in self?.update() }
  }
  func update() {
    let state = PillState(workspace)
    let proposal = workspace.proposal
    announce(state, proposal)
    leaving?.cancel()
    if let stays = state?.stays, proposal == nil {
      let notice = workspace.notice
      leaving = Task { [weak self] in
        guard (try? await Task.sleep(for: .seconds(stays))) != nil, let self else { return }
        if self.workspace.notice == notice { self.workspace.notice = nil }
      }
    }
    // The guide shows its own pill next to the key.
    guard !workspace.practising, state != nil || proposal != nil else {
      floating?.hide(still: prefersStillness)
      floating = nil
      return
    }
    // A resting pill may have been left on another screen, or something may cover it now.
    if model.state?.resting == true, state?.resting != true { spot = nil }
    model.state = state
    model.proposal = proposal
    let isNew = floating == nil
    if isNew {
      let view = Hosting(rootView: Root(shown: model, workspace: workspace, strings: strings) { [weak self] in
        self?.answer()
      } resized: { [weak self] in
        // Moving the window while SwiftUI draws it is not allowed: wait for this pass to end.
        DispatchQueue.main.async { self?.place() }
      })
      view.sizingOptions = [.intrinsicContentSize]
      floating = Floating(view, finish: .pillBody, radius: Radius.pill, level: .statusBar)
      floating?.panel.setAccessibilityLabel("Talkie")
    }
    if isNew { spot = nil }
    floating?.panel.contentView?.layoutSubtreeIfNeeded()
    place()
    if isNew { floating?.show(sliding: 8, still: prefersStillness) }
  }
  /// Where the pill stands while it is up: the screen with the focused window, above the Dock and
  /// above whatever another app floats in the same place.
  private var spot: (screen: NSRect, y: CGFloat)?
  private func place() {
    floating?.layout { size in
      let spot = self.spot ?? {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let area = CGRect(
          x: screen.midX - 170, y: screen.minY + Space.s6, width: 340, height: max(size.height, 66))
        return (screen, Self.clear(area, below: screen.minY + 220))
      }()
      self.spot = spot
      return CGPoint(x: (spot.screen.midX - size.width / 2).rounded(), y: spot.y)
    }
  }
  private static func clear(_ area: CGRect, below limit: CGFloat) -> CGFloat {
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
      as? [[String: Any]] ?? []
    let others: [CGRect] = windows.compactMap { window in
      guard let layer = window[kCGWindowLayer as String] as? Int, layer > 0,
        window[kCGWindowOwnerPID as String] as? pid_t != getpid(),
        (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
        let bounds = window[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds), frame.width < 700, frame.height < 200
      else { return nil }
      return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    }
    var spot = area
    for other in others.sorted(by: { $0.minY < $1.minY }) where other.intersects(spot) {
      spot.origin.y = other.maxY + 10
    }
    return min(spot.minY, limit)
  }
  private func answer() {
    let notice = workspace.notice
    workspace.perform(.dismissNotice)
    switch notice {
    case .saved, .disconnected, .untranscribed: openHistory()
    case .microphone, .model: openMenu()
    default: break
    }
  }
  private func announce(_ state: PillState?, _ proposal: Proposal?) {
    let key = proposal.map { $0.copyOnly ? "pill.copyOnly" : "pill.replace" } ?? state?.text ?? ""
    guard key != spoken else { return }
    spoken = key
    guard !key.isEmpty else { return }
    let text = [proposal?.replacement, strings.text(key)].compactMap { $0 }.joined(separator: ". ")
    NSAccessibility.post(
      element: NSApp as Any, notification: .announcementRequested,
      userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
  }
}
