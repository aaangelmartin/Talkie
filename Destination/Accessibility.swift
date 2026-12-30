import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Contracts
import Synchronization

// AX references are immutable identities. Each reader has its own absolute deadline.
struct Reader {
  static func nearbyRange(count: Int, cursor: Int?, terminal: Bool) -> NSRange {
    let start = terminal ? max(0, count - 4000) : max(0, min(count, cursor ?? count) - 1024)
    return NSRange(location: start, length: min(count - start, terminal ? 4000 : 2048))
  }

  let end: ContinuousClock.Instant
  init(_ end: ContinuousClock.Instant = .now + .milliseconds(40)) { self.end = end }

  func ready(_ element: AXUIElement) -> Bool {
    let remaining = ContinuousClock.now.duration(to: end)
    guard remaining > .microseconds(100) else { return false }
    let parts = remaining.components
    let seconds = Float(parts.seconds) + Float(parts.attoseconds) / 1e18
    return AXUIElementSetMessagingTimeout(element, seconds) == .success
  }

  func get(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard ready(element),
      AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success
    else { return nil }
    return value
  }

  func child(_ element: AXUIElement, _ key: String) -> AXUIElement? {
    guard let value = get(element, key), CFGetTypeID(value) == AXUIElementGetTypeID() else {
      return nil
    }
    return (value as! AXUIElement)
  }

  func safe(_ element: AXUIElement) -> Bool {
    guard !IsSecureEventInputEnabled(),
      let role = get(element, kAXRoleAttribute) as? String,
      [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
      ready(element)
    else { return false }
    var value: CFTypeRef?
    switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &value) {
    case .noValue, .attributeUnsupported: return true
    case .success:
      guard let subrole = value as? String else { return false }
      return !subrole.localizedCaseInsensitiveContains("secure")
        && !subrole.localizedCaseInsensitiveContains("password")
    default: return false
    }
  }

  func range(_ element: AXUIElement, _ key: String = kAXSelectedTextRangeAttribute) -> NSRange? {
    guard let raw = get(element, key), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var result = CFRange()
    guard AXValueGetValue(raw as! AXValue, .cfRange, &result),
      result.location >= 0, result.length >= 0, result.location <= Int.max - result.length
    else { return nil }
    return NSRange(location: result.location, length: result.length)
  }

  func string(_ element: AXUIElement, _ range: NSRange) -> String? {
    var request = CFRange(location: range.location, length: range.length)
    var value: CFTypeRef?
    guard safe(element), let parameter = AXValueCreate(.cfRange, &request), ready(element),
      AXUIElementCopyParameterizedAttributeValue(
        element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value) == .success
    else { return nil }
    return value as? String
  }

  private func selectedText(_ element: AXUIElement) -> String? {
    guard safe(element) else { return nil }
    return get(element, kAXSelectedTextAttribute) as? String
  }

  func context(_ field: Field, _ element: AXUIElement) -> Context {
    let root = AXUIElementCreateApplication(field.pid)
    guard let focused = child(root, kAXFocusedUIElementAttribute), CFEqual(focused, element),
      safe(focused)
    else { return Context() }
    var result = Context()
    let selection = range(focused)
    if let selection, selection.length > 0, selection.length <= 65536,
      let text = string(focused, selection) ?? selectedText(focused),
      text.utf16.count == selection.length, range(focused) == selection
    {
      result.selection = text
      result.selectionRange = selection
    }
    let terminal = ["com.apple.Terminal", "com.mitchellh.ghostty", "com.googlecode.iterm2"]
      .contains(field.bundleID)
    if let count = get(focused, kAXNumberOfCharactersAttribute) as? Int, count >= 0 {
      let span = Self.nearbyRange(count: count, cursor: selection?.location, terminal: terminal)
      result.nearby = string(focused, span) ?? ""
      if !terminal, let visible = range(focused, kAXVisibleCharacterRangeAttribute),
        NSMaxRange(visible) <= count
      {
        result.window =
          string(focused, NSRange(location: visible.location, length: min(visible.length, 4096)))
          ?? ""
      }
    }
    if let window = child(root, kAXFocusedWindowAttribute),
      let title = get(window, kAXTitleAttribute) as? String
    {
      result.window = [String(title.prefix(512)), result.window].filter { !$0.isEmpty }.joined(
        separator: "\n")
    }
    guard safe(focused), let final = child(root, kAXFocusedUIElementAttribute),
      CFEqual(final, focused)
    else { return Context() }
    return result
  }
}

private struct Identity: @unchecked Sendable {
  let element: AXUIElement
}

@MainActor final class SystemEditor: EditorAccess {
  var changed: Sink<Void>?
  private var field: Field?
  private var element: AXUIElement?
  private var observer: AXObserver?
  private var excluded: Set<String>
  private var electron: Set<String>
  private var activated = [pid_t: NSRunningApplication]()
  private var enabled = Set<pid_t>()
  private var subscriptions = [(NotificationCenter, NSObjectProtocol)]()
  private var locked = false

  init(excluded: Set<String>, electron: Set<String>) {
    self.excluded = excluded
    self.electron = electron
    let center = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didActivateApplicationNotification,
      NSWorkspace.didDeactivateApplicationNotification,
      NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.didWakeNotification,
    ] {
      listen(center, name) { editor in
        editor.invalidate()
        if name == NSWorkspace.didActivateApplicationNotification { editor.activate() }
      }
    }
    let distributed = DistributedNotificationCenter.default()
    for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
      listen(distributed, Notification.Name(name)) { editor in
        editor.locked = name == "com.apple.screenIsLocked"
        editor.invalidate()
      }
    }
    listen(.default, NSApplication.willTerminateNotification) { $0.revert() }
    activate()
  }

  private func listen(
    _ center: NotificationCenter, _ name: Notification.Name,
    _ body: @escaping @MainActor @Sendable (SystemEditor) -> Void
  ) {
    let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { if let self { body(self) } }
    }
    subscriptions.append((center, token))
  }

  isolated deinit {
    for (center, token) in subscriptions { center.removeObserver(token) }
    detach()
    revert()
  }

  func configure(excluded: Set<String>, electron: Set<String>) {
    invalidate()
    revert()
    self.excluded = excluded
    self.electron = electron
    activate()
  }

  /// Electron apps hide their text fields until an assistive app asks for them.
  private static func isElectron(_ app: NSRunningApplication) -> Bool {
    guard let frameworks = app.bundleURL?.appendingPathComponent("Contents/Frameworks") else { return false }
    return FileManager.default.fileExists(
      atPath: frameworks.appendingPathComponent("Electron Framework.framework").path)
  }

  private func allowed(_ bundle: String) -> Bool {
    let name = bundle.lowercased()
    return !excluded.contains(bundle)
      && ![
        "1password", "agilebits", "bitwarden", "dashlane", "keepass", "strongbox",
        "password", "keychain", "lastpass", "protonpass", "proton.pass", "keepersecurity",
        "enpass", "nordpass", "roboform", "safeincloud",
      ].contains(where: name.contains)
  }

  private func activate() {
    guard !locked, AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
      let bundle = app.bundleIdentifier, allowed(bundle),
      electron.contains(bundle) || Self.isElectron(app),
      activated[app.processIdentifier]?.isTerminated != false
    else { return }
    let pid = app.processIdentifier
    enabled.remove(pid)
    activated[pid] = app
    let root = AXUIElementCreateApplication(pid)
    let reader = Reader()
    let key = "AXManualAccessibility"
    guard reader.get(root, key) as? Bool != true, reader.ready(root),
      AXUIElementSetAttributeValue(root, key as CFString, kCFBooleanTrue) == .success
    else { return }
    enabled.insert(pid)
  }

  private func revert() {
    for pid in enabled where activated[pid]?.isTerminated == false {
      let root = AXUIElementCreateApplication(pid)
      if Reader().ready(root) {
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanFalse)
      }
    }
    enabled.removeAll()
    activated.removeAll()
  }

  private func detach() {
    if let observer {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
    observer = nil
  }

  private func invalidate() {
    let notify = field != nil
    field = nil
    element = nil
    detach()
    if notify { changed?(()) }
  }

  /// Apps also announce focus when nothing moved, for example while they build their tree.
  private func refocused() {
    if let field, let element, let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier == field.pid,
      let focused = Reader().child(AXUIElementCreateApplication(field.pid), kAXFocusedUIElementAttribute),
      CFEqual(element, focused)
    { return }
    invalidate()
  }

  func current() -> Field? { resolve(again: true) }
  private func resolve(again: Bool) -> Field? {
    guard !locked, AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
      let app = NSWorkspace.shared.frontmostApplication, let bundle = app.bundleIdentifier,
      allowed(bundle)
    else {
      invalidate()
      return nil
    }
    let pid = app.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    let reader = Reader()
    if field?.pid != pid || field?.bundleID != bundle { invalidate() }
    if observer == nil {
      var watcher: AXObserver?
      guard reader.ready(root),
        AXObserverCreate(
          pid,
          { _, _, _, info in
            guard let info else { return }
            let editor = Unmanaged<SystemEditor>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { editor.refocused() }
          }, &watcher) == .success, let watcher,
        AXObserverAddNotification(
          watcher, root, kAXFocusedUIElementChangedNotification as CFString,
          Unmanaged.passUnretained(self).toOpaque()) == .success
      else { return nil }
      observer = watcher
      CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(watcher), .commonModes)
    }
    guard let focused = reader.child(root, kAXFocusedUIElementAttribute), reader.safe(focused),
      app.isActive
    else {
      invalidate()
      return nil
    }
    if let element, !CFEqual(element, focused) {
      // Another field: the old one is gone for good, but this one is a valid destination.
      invalidate()
      return again ? resolve(again: false) : nil
    }
    element = focused
    if field == nil { field = Field(pid, UUID(), bundle) }
    return field
  }

  func state(_ field: Field) -> EditorState? {
    let reader = Reader()
    guard
      !["com.apple.Terminal", "com.mitchellh.ghostty", "com.googlecode.iterm2"].contains(
        field.bundleID),
      current() == field, let element, let range = reader.range(element),
      let count = reader.get(element, kAXNumberOfCharactersAttribute) as? Int,
      count <= 65536, NSMaxRange(range) <= count, reader.safe(element),
      let value = reader.get(element, kAXValueAttribute) as? String, value.utf16.count == count,
      Range(range, in: value) != nil
    else { return nil }
    return EditorState(value: value, selection: range)
  }

  func context(_ field: Field) async -> Context {
    guard self.field == field, let element else { return Context() }
    let identity = Identity(element: element)
    let deadline = ContinuousClock.now + .milliseconds(40)
    let result: Context = await withCheckedContinuation { continuation in
      let once = Mutex<CheckedContinuation<Context, Never>?>(continuation)
      DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(40)) {
        once.withLock {
          $0?.resume(returning: Context())
          $0 = nil
        }
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let context = Reader(deadline).context(field, identity.element)
        once.withLock {
          $0?.resume(returning: .now < deadline ? context : Context())
          $0 = nil
        }
      }
    }
    return self.field == field && !Task.isCancelled ? result : Context()
  }

  func inserted(_ field: Field, start: Int, outside: Int) -> String? {
    let reader = Reader()
    guard current() == field, let element,
      let count = reader.get(element, kAXNumberOfCharactersAttribute) as? Int,
      count >= outside, count - outside <= 65536,
      let cursor = reader.range(element), cursor.location >= start,
      NSMaxRange(cursor) <= start + (count - outside)
    else { return nil }
    return reader.string(element, NSRange(location: start, length: count - outside))
  }

  // Never send Undo or Backspace. Only edit a range that AX can read back exactly.
  func remove(_ range: NSRange, from original: EditorState, in field: Field) -> Bool {
    guard state(field) == original, let element, range.length > 0 else { return false }
    var span = CFRange(location: range.location, length: range.length)
    let selected = EditorState(value: original.value, selection: range)
    guard let value = AXValueCreate(.cfRange, &span),
      let expected = selected.replacing(with: ""), current() == field,
      AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success,
      state(field) == selected, current() == field, !Task.isCancelled,
      AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, "" as CFString) == .success
    else { return false }
    return state(field) == expected
  }

  func post(_ key: UInt16, to field: Field) -> Bool {
    guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false),
      current() == field
    else { return false }
    down.flags = key == 9 ? .maskCommand : []
    up.flags = down.flags
    down.postToPid(field.pid)
    up.postToPid(field.pid)
    return true
  }
}
