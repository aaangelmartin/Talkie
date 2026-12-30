import Contracts
import Foundation

/// Deterministic UI fixtures. No permission prompts, editor access, audio or network.
public enum Preview: String, CaseIterable, Sendable {
  case firstRun, permissions, downloading, verifying, downloadFailed, preparing, ready
  case opening, recording, closing, transcribing, secondCapture, pasting, interruption, retry
  case lostFocus, sleep, saved, confirm, cancelled, error, disabledShortcut, limited
  case connecting, connected, disconnected, bluetoothPermission, remoteFailed, searching
  case rewriting, proposal, copyOnly, unavailable, timeout, approval, history, recovered
  @MainActor public func make() -> Workspace {
    let w = Workspace()
    w.devices.model = .ready
    w.devices.microphones = [Device("mac", name: "MacBook Pro", state: .selected)]
    w.devices.triggers = [Device("keyboard", name: "⌘", state: .selected)]
    switch self {
    case .firstRun: w.devices.model = .missing; w.status = "download"
    case .permissions: w.status = "permissions"; w.devices.microphones = []
    case .downloading: w.devices.model = .downloading(received: 172000000, total: 632314500)
    case .verifying: w.devices.model = .verifying
    case .downloadFailed: w.devices.model = .failed; w.status = "downloadError"
    case .preparing: w.devices.model = .preparing
    case .ready: break
    case .opening, .recording, .closing, .secondCapture:
      w.capture = self == .opening ? .opening : self == .closing ? .closing : .recording
      w.status = "recording"
      w.devices.commandReturn = .active
      w.level = self == .opening ? 0 : 0.62
      if self == .secondCapture { w.queued = 2; w.delivery = .transcribing }
    case .transcribing, .pasting, .retry, .interruption:
      w.queued = 1
      w.delivery = self == .pasting ? .pasting : .transcribing
      w.status = self == .retry ? "retry" : "waiting"
      w.interrupted = self == .interruption
    case .lostFocus, .sleep, .saved: w.status = "saved"
    case .confirm: w.status = "confirm"
    case .cancelled: w.status = "ready"
    case .error: w.status = "error"
    case .disabledShortcut: w.devices.commandReturn = .unavailable
    case .limited: w.devices.languageLimited = true
    case .connecting: w.devices.link = .connecting
    case .connected: w.devices.link = .connected(epoch: 1)
    case .disconnected: w.devices.link = .disconnected
    case .bluetoothPermission: w.devices.link = .permissionRequired
    case .remoteFailed: w.devices.link = .failed
    case .searching: w.devices.link = .searching
    case .rewriting: w.status = "rewriting"
    case .proposal, .copyOnly:
      w.status = self == .proposal ? "proposal" : "copyOnly"
      w.proposal = Proposal("See you tomorrow.", "Nos vemos mañana.", copyOnly: self == .copyOnly)
    case .unavailable: w.status = "rewriteUnavailable"
    case .timeout: w.status = "rewriteTimeout"
    case .approval: w.loginApproval = true; w.status = "approval"
    case .history, .recovered:
      let audio = Audio(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        URL(fileURLWithPath: "/virtual/clip.pcm"), 24000, incomplete: self == .recovered)
      if self == .recovered { w.recovered = [audio] }
      else {
        w.history = [Entry(audio, Transcript("Hola."), "Hola.", "notes", date: Date(timeIntervalSince1970: 0))]
      }
    }
    w.preferences.dji = w.devices.link != .disabled
    return w
  }
}
