import Contracts
import Foundation

struct EditorState: Equatable {
  /// Web editors keep a line break in an empty field and drop it when text arrives, or the reverse.
  func matches(_ expected: EditorState) -> Bool {
    guard self != expected else { return true }
    let own = value.hasSuffix("\n") ? String(value.dropLast()) : value
    let other = expected.value.hasSuffix("\n") ? String(expected.value.dropLast()) : expected.value
    return selection == expected.selection && own.utf16.elementsEqual(other.utf16)
  }

  let value: String
  let selection: NSRange

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.selection == rhs.selection && lhs.value.utf16.elementsEqual(rhs.value.utf16)
  }

  func replacing(with text: String) -> Self? {
    guard Range(selection, in: value) != nil else { return nil }
    return Self(
      value: (value as NSString).replacingCharacters(in: selection, with: text),
      selection: NSRange(location: selection.location + text.utf16.count, length: 0))
  }
}

@MainActor protocol EditorAccess: AnyObject {
  var changed: Sink<Void>? { get set }
  func current() -> Field?
  func state(_ field: Field) -> EditorState?
  func context(_ field: Field) async -> Context
  func remove(_ range: NSRange, from state: EditorState, in field: Field) -> Bool
  func post(_ key: UInt16, to field: Field) -> Bool
}

@MainActor protocol Clipboard: AnyObject {
  var count: Int { get }
  func save() throws -> (@MainActor () -> Void)?
  func offer(_ text: String, rollback: (@MainActor () -> Void)?) -> Offer?
}

struct Offer {
  let count: Int
  let read: () -> Bool
}

@MainActor public final class FocusedDestination: Contracts.Destination {
  private let editor: any EditorAccess
  private let board: any Clipboard
  private var change: Sink<Void>?
  private var busy = false
  private var unresolved: Int?
  private var receipt: (field: Field, state: EditorState, range: NSRange)?
  /// The field that took the last text without being able to show it.
  private var taken: Field?
  private var expiration: Task<Void, Never>?
  private var watch: CorrectionWatch?
  private let timeout: Duration, grace: Duration
  private var settling: Task<Void, Never>?

  public convenience init(excluded: Set<String> = [], electron: Set<String> = []) {
    self.init(
      editor: SystemEditor(excluded: excluded, electron: electron), board: SystemClipboard())
  }

  init(editor: any EditorAccess, board: any Clipboard, timeout: Duration = .seconds(1), grace: Duration = .milliseconds(400)
  ) {
    self.editor = editor
    self.board = board
    self.timeout = timeout
    self.grace = grace
    editor.changed = { [weak self] _ in
      self?.reset()
      self?.change?(())
    }
  }

  public func configure(excluded: Set<String>, electron: Set<String>) {
    (editor as? SystemEditor)?.configure(excluded: excluded, electron: electron)
  }

  private func reset() {
    expiration?.cancel()
    expiration = nil
    receipt = nil
    taken = nil
    watch?.stop()
    watch = nil
  }

  public func observe(_ change: @escaping Sink<Void>) { self.change = change }
  public func current() -> Field? { editor.current() }
  public func context(_ field: Field) async -> Context { await editor.context(field) }

  public func paste(_ text: String, into field: Field) async -> Paste {
    await deliver(text, into: field, replacing: nil)
  }

  // The host must retain the original UTF-16 range and complete text with the proposal.
  public func replace(_ text: String, into field: Field, selection: String, range: NSRange) async
    -> Paste
  {
    await deliver(text, into: field, replacing: (selection, range))
  }

  private func deliver(
    _ text: String, into field: Field, replacing original: (String, NSRange)?
  ) async -> Paste {
    // Core serializes deliveries. Never let a reentrant caller steal an outstanding offer.
    guard !busy else { return .blocked }
    busy = true
    defer { busy = false }
    await settling?.value
    reset()
    guard text == "\n" || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      !Task.isCancelled, current() == field, board.count != unresolved
    else { return .blocked }
    let initial = board.count
    let restore: (@MainActor () -> Void)?
    do { restore = try board.save() } catch { return .blocked }
    guard board.count == initial, current() == field else { return .blocked }
    let before = editor.state(field)
    if let (selection, range) = original {
      guard let before, before.selection == range, range.length > 0,
        let indices = Range(range, in: before.value),
        before.value[indices].utf16.elementsEqual(selection.utf16)
      else { return .blocked }
    }
    let expected = before?.replacing(with: text)
    guard current() == field, board.count == initial, !Task.isCancelled,
      let offer = board.offer(text, rollback: restore)
    else { return .blocked }
    guard editor.state(field) == before, current() == field, !Task.isCancelled,
      board.count == offer.count, editor.post(9, to: field)
    else {
      // Nothing was dispatched. Roll back our own unpublished transaction.
      if board.count == offer.count { restore?() }
      return .blocked
    }

    // A provider callback has no reader PID. A clipboard manager can be first. Many apps never
    // let us confirm the paste, so an ambiguous offer stays a little longer and then gives the
    // clipboard back. The next dictation waits for that instead of failing.
    unresolved = offer.count
    defer { if unresolved == offer.count { settle(offer, restore) } }
    let deadline = ContinuousClock.now + timeout
    repeat {
      guard !Task.isCancelled, current() == field else { return .blocked }
      guard board.count == offer.count else { return .unverified }
      if offer.read(), let expected, let before, expected != before,
        !expected.value.utf16.elementsEqual(before.value.utf16),
        let landed = editor.state(field), landed.matches(expected), current() == field,
        board.count == offer.count
      {
        // Let queued focus/lock notifications invalidate the token before granting Return.
        await Task.yield()
        guard !Task.isCancelled, current() == field else { return .blocked }
        guard board.count == offer.count, editor.state(field) == landed,
          current() == field, board.count == offer.count
        else { return .unverified }
        unresolved = nil
        restore?()
        guard current() == field, !Task.isCancelled else { return .blocked }
        // A rewrite is never a dictation receipt for a later delete or automatic Return.
        if original != nil { return .verified }
        receipt = (
          field, landed, NSRange(location: before.selection.location, length: text.utf16.count)
        )
        expiration = Task { [weak self] in
          do { try await Task.sleep(for: .seconds(60)) } catch { return }
          self?.reset()
        }
        return .verified
      }
      if offer.read() && expected == nil { break }
      try? await Task.sleep(for: .milliseconds(10))
    } while ContinuousClock.now < deadline
    guard before == nil, offer.read() else { return .unverified }
    // Give a slow reader a moment: a Return must never overtake the text.
    try? await Task.sleep(for: grace / 3)
    guard !Task.isCancelled, current() == field else { return .blocked }
    guard board.count == offer.count else { return .unverified }
    taken = field
    return .taken
  }

  private func settle(_ offer: Offer, _ restore: (@MainActor () -> Void)?) {
    let wait = offer.read() ? grace : grace * 5
    settling = Task { [weak self] in
      try? await Task.sleep(for: wait)
      guard let self else { return }
      if board.count == offer.count { restore?() }
      if unresolved == offer.count { unresolved = nil }
      settling = nil
    }
  }

  public func deleteLast(in field: Field) -> Bool {
    guard !busy, !Task.isCancelled, let proof = receipt, proof.field == field,
      current() == field, editor.state(field) == proof.state else { return false }
    reset()
    return editor.remove(proof.range, from: proof.state, in: field)
  }

  // An explicit physical link press carries no authority to reuse a paste receipt.
  public func pressReturn(in field: Field) {
    guard !busy, !Task.isCancelled, current() == field else { return }
    reset()
    _ = editor.post(36, to: field)
  }

  public func enter(_ field: Field) {
    let proof = receipt
    let taken = taken
    reset()
    if taken == field, !busy, !Task.isCancelled, current() == field {
      _ = editor.post(36, to: field)
      return
    }
    guard !busy, !Task.isCancelled, let proof, proof.field == field,
      current() == field, editor.state(field) == proof.state, current() == field
    else { return }
    _ = editor.post(36, to: field)
  }

  public func corrections(_ id: UUID, in field: Field, emit: @escaping Sink<Correction>) {
    guard let proof = receipt, field == proof.field, current() == field,
      let system = editor as? SystemEditor
    else { return }
    watch?.stop()
    watch = CorrectionWatch(id, field, proof.state, proof.range, system, emit)
  }
}
