import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Contracts
import Synchronization

// A read is only a signal to release the queue. It cannot prove insertion.
private final class ClipboardText: NSObject, NSPasteboardItemDataProvider, Sendable {
  let text: String
  let read = Mutex(false)
  init(_ text: String) { self.text = text }
  func pasteboard(
    _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
    provideDataForType type: NSPasteboard.PasteboardType
  ) {
    if item.setString(text, forType: type) { read.withLock { $0 = true } }
  }
}

@MainActor public final class FocusedDestination: Contracts.Destination {
  private var element: AXUIElement?
  private var field: Field?
  private var observer: AXObserver?
  private var change: Sink<Void>?
  private var activation: NSObjectProtocol?
  public init() {}
  public func observe(_ change: @escaping Sink<Void>) {
    self.change = change
    let center = NSWorkspace.shared.notificationCenter
    if let activation { center.removeObserver(activation) }
    activation = center.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.invalidate() }
    }
  }
  private func invalidate() {
    element = nil
    field = nil
    if let observer {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
    observer = nil
    change?(())
  }
  private func attribute(_ name: String, _ source: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(source, name as CFString, &value) == .success else {
      return nil
    }
    return value
  }
  public func current() -> Field? {
    guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
      let app = NSWorkspace.shared.frontmostApplication, let bundle = app.bundleIdentifier
    else { return nil }
    let pid = app.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root, 0.04)
    guard let value = attribute(kAXFocusedUIElementAttribute, root),
      CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    let focused = value as! AXUIElement
    guard let role = attribute(kAXRoleAttribute, focused) as? String,
      [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
      attribute(kAXSubroleAttribute, focused) as? String != kAXSecureTextFieldSubrole
    else { return nil }
    if let field, field.pid == pid, let element, CFEqual(element, focused) { return field }
    if field != nil { invalidate() }
    var watcher: AXObserver?
    guard
      AXObserverCreate(
        pid,
        { _, _, _, info in
          let owner = Unmanaged<FocusedDestination>.fromOpaque(info!).takeUnretainedValue()
          MainActor.assumeIsolated { owner.invalidate() }
        }, &watcher) == .success, let watcher,
      AXObserverAddNotification(
        watcher, root, kAXFocusedUIElementChangedNotification as CFString,
        Unmanaged.passUnretained(self).toOpaque()) == .success
    else { return nil }
    observer = watcher
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(watcher), .commonModes)
    element = focused
    field = Field(pid, UUID(), bundle)
    return field
  }
  public func context(_ field: Field) async -> Context { Context() }
  public func corrections(_ id: UUID, in field: Field, emit: @escaping Sink<Correction>) {}
  private var previous: (ClipboardText, Int)?
  public func paste(_ text: String, into field: Field) async -> Paste {
    guard !Task.isCancelled, !text.isEmpty, current() == field else { return .blocked }
    let board = NSPasteboard.general
    if let (prior, count) = previous, count == board.changeCount, !prior.read.withLock({ $0 }) {
      return .blocked
    }
    let provider = ClipboardText(text)
    let item = NSPasteboardItem()
    guard item.setDataProvider(provider, forTypes: [.string]) else { return .blocked }
    board.clearContents()
    guard board.writeObjects([item]), post(9, .maskCommand, field) else { return .blocked }
    let count = board.changeCount
    previous = (provider, count)
    let deadline = ContinuousClock.now + .seconds(1)
    while !provider.read.withLock({ $0 }) && board.changeCount == count
      && ContinuousClock.now < deadline
    {
      if Task.isCancelled { return .blocked }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return .unverified
  }
  public func enter(_ field: Field) { _ = post(36, [], field) }
  private func post(_ key: CGKeyCode, _ flags: CGEventFlags, _ field: Field) -> Bool {
    guard current() == field,
      let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
    else { return false }
    down.flags = flags
    up.flags = flags
    down.postToPid(field.pid)
    up.postToPid(field.pid)
    return true
  }
}
