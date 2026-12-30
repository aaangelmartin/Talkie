import Foundation

/// Turns what the session reports into what the interface shows. The session keeps its own rules:
/// this only listens to its callbacks, so the same code runs in the app and against the simulators.
@MainActor public final class Feedback {
  private let workspace: Workspace
  private var waiting = [UUID]()
  private var lost = false, switched = false, quiet = false, asleep = false
  private var attempt = false
  /// Called with each entry once its outcome is known.
  public var settled: Sink<Entry> = { _ in }
  public init(_ workspace: Workspace) { self.workspace = workspace }

  public func gesture(_ gesture: Gesture) {
    switch gesture {
    case .press: workspace.held = true
    case .release: workspace.held = false
    // The user is using another shortcut, so a flash of "Cancelled" would only distract.
    case .chord: (workspace.held, quiet) = (false, true)
    case .send, .cancel: workspace.held = false
    default: break
    }
    if workspace.practising, workspace.capture == .recording {
      switch gesture {
      case .press, .toggle, .orange: workspace.tried.insert(.talk)
      default: break
      }
    }
    if Self.starts(gesture) {
      quiet = false
      attempt = workspace.capture == .idle && workspace.queued == 0 && workspace.proposal == nil
    }
  }
  private static func starts(_ gesture: Gesture) -> Bool {
    switch gesture {
    case .press, .toggle, .orange: true
    default: false
    }
  }
  /// Call after the session has handled the gesture.
  public func after(_ gesture: Gesture) {
    quiet = false
    switch gesture {
    // A press waits for its release: until then it may be the start of another shortcut.
    case .release, .toggle, .orange:
      if attempt { show(.field) }
      attempt = false
    case .chord: attempt = false
    default: break
    }
  }
  public func phases(_ capture: CapturePhase, _ delivery: DeliveryPhase, _ interrupted: Bool) {
    let starting = workspace.capture == .idle && capture != .idle
    if starting {
      attempt = false
      workspace.notice = nil
      (lost, switched, asleep) = (false, false, false)
    }
    if workspace.capture != capture { workspace.capture = capture }
    if workspace.delivery != delivery { workspace.delivery = delivery }
    workspace.interrupted = interrupted
    if interrupted && !asleep && !lost {
      lost = true
      workspace.notice = .disconnected
    }
  }
  public func queued(_ count: Int) {
    workspace.queued = count
    if count == 0 && workspace.capture == .idle { settleRest() }
  }
  public func focusLost() { switched = true }
  public func sleeping() { asleep = true }
  public func status(_ key: String) {
    workspace.status = key
    switch key {
    case "saved": show(.saved)
    case "confirm": show(.confirm)
    case "download": show(.model)
    case "deleted": show(.deleted)
    case "deleteUnavailable": show(.undeletable)
    case "rewriteUnavailable": show(.rewriteUnavailable)
    case "rewriteTimeout": show(.rewriteTimeout)
    case "rewriteLength": show(.rewriteLength)
    case "error": show(workspace.queued > 0 ? .untranscribed : .microphone)
    case "ready" where workspace.notice == .confirm: workspace.notice = nil
    default: break
    }
  }
  public func tone(_ tone: Tone) {
    switch tone {
    case .done where workspace.status != "deleted": show(.pasted)
    case .sent:
      if workspace.practising { workspace.tried.insert(.send) }
      show(.sent)
    case .cancel:
      settleRest(as: .cancelled)
      if workspace.practising { workspace.tried.insert(.cancel) }
      if !quiet { workspace.notice = .cancelled }
    default: break
    }
  }
  private func show(_ notice: Notice) {
    // The disconnection explains what follows it, and it already says the text is safe.
    guard !lost || ![.saved, .pasted].contains(notice) else { return }
    workspace.notice = notice
  }
  public func saved(_ entry: Entry) {
    guard entry.text.contains(where: { !$0.isWhitespace }) else {
      if !lost { workspace.notice = .silence }
      return
    }
    workspace.history.insert(entry, at: 0)
    waiting.append(entry.audio.id)
  }
  /// The destination accepted this text.
  public func delivered(_ text: String) {
    guard let i = waiting.firstIndex(where: { id in
      workspace.history.contains { $0.audio.id == id && $0.text == text }
    }) else { return }
    settle(waiting.remove(at: i), .pasted)
  }
  private func settleRest(as outcome: Entry.Outcome? = nil) {
    let ids = waiting
    waiting = []
    for id in ids { settle(id, outcome ?? (asleep ? .asleep : switched ? .switched : .blocked)) }
  }
  private func settle(_ id: UUID, _ outcome: Entry.Outcome) {
    guard let i = workspace.history.firstIndex(where: { $0.audio.id == id }) else { return }
    workspace.history[i].outcome = outcome
    settled(workspace.history[i])
  }
}
