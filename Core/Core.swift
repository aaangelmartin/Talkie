import Contracts
import Foundation

public enum Event: Sendable {
  case gesture(Gesture)
  case opened(UUID)
  case closed(UUID, Audio?)
  case recognized(UUID, String?)
  case pasted(UUID, Paste)
  case commandFinished(UUID)
  case spokenSend(UUID, recognizedAt: Int)
  case remoteDisconnected
  case lostFocus, sleep
  case interrupted(UUID)
  case tick
}
public enum Effect: Sendable {
  case open(UUID)
  case close(UUID)
  case discard(UUID)
  case cancel(UUID)
  case recognize(Audio)
  case deliver(UUID, Field, String)
  case pressReturn(Field)
  case enter(UUID?, Field)
  case savedOnly(UUID)
  case confirm(UUID)
  /// Come back with a tick after these milliseconds.
  case wait(Int)
}
public struct Coordinator: Sendable {
  public enum Phase: Sendable { case opening, recording, closing }
  public struct Job: Sendable {
    public let id: UUID
    public fileprivate(set) var field: Field?
    public fileprivate(set) var send = false, incomplete = false
    fileprivate var text: String?
    public fileprivate(set) var pasting = false
    /// Nothing is pasted before this moment, so pressing both buttons can still cancel it.
    fileprivate var earliest = 0
  }
  public private(set) var capture: Job?
  public private(set) var phase: Phase?
  public private(set) var queue = [Job]()
  private var started = 0, down: Int?, epoch: UInt64?, lastLink: Int?
  private var provisional = false
  /// Two buttons of the microphone this close together are one gesture.
  private static let together = 250
  private var pressed: (orange: Int?, link: Int?) = (nil, nil)
  public private(set) var awaitingLink = false
  /// False while the key is still down and may turn out to be another shortcut.
  public var isConfirmed: Bool { capture != nil && !(provisional && down != nil) }
  private let preferences: Preferences
  public init(_ preferences: Preferences = Preferences()) { self.preferences = preferences }

  // The host serializes events and executes synchronous effects before the next input.
  // recognized means both recognition and durable history insertion succeeded.
  public mutating func handle(_ event: Event, at now: Int, field: Field?, nextID: UUID = UUID())
    -> [Effect]
  {
    var effects = [Effect]()
    switch event {
    case .remoteDisconnected:
      epoch = nil
      awaitingLink = false
    case .gesture(let gesture):
      switch gesture {
      case .connected(let value):
        epoch = value
      case .press:
        guard down == nil, phase != .closing else { break }
        down = now
        provisional = capture == nil
        if provisional { begin(nextID, field, now, &effects) }
      case .release:
        // A tap starts and the next one stops. How long the key stays down does not matter.
        guard down != nil else { break }
        if !provisional { close(field, &effects) }
        down = nil
        provisional = false
      case .chord:
        if provisional { discard(&effects) }
        down = nil
        provisional = false
      case .cancel:
        down = nil
        provisional = false
        if capture != nil {
          discard(&effects)
        } else if let job = queue.popLast() {
          effects.append(.cancel(job.id))
        } else {
          awaitingLink = false
        }
      case .orange(let generation, let time):
        guard generation == epoch, (0...1000).contains(now - time) else { break }
        pressed.orange = time
        if let link = pressed.link, abs(time - link) <= Self.together, cancelBoth(&effects) { break }
        if capture == nil {
          begin(nextID, field, time, &effects)
        } else if time - started < 300 {
          discard(&effects)
        } else {
          close(field, &effects)
          capture?.earliest = now + Self.together
        }
      case .toggle:
        if capture == nil { begin(nextID, field, now, &effects) } else { close(field, &effects) }
      case .link(let generation, let time):
        guard acceptLink(generation, time, now) else { break }
        pressed.link = time
        if let orange = pressed.orange, abs(time - orange) <= Self.together, cancelBoth(&effects) { break }
        let wasCapturing = capture != nil
        send(field, idle: true, &effects)
        if wasCapturing { capture?.earliest = now + Self.together }
      case .send: send(field, idle: false, &effects)
      }
    case .opened(let id):
      if capture?.id == id && phase == .opening { phase = .recording }
    case .closed(let id, let audio):
      guard var job = capture, job.id == id else { break }
      reset()
      if let audio, audio.id == id, audio.samples > 0 {
        job.incomplete = job.incomplete || audio.incomplete
        if job.incomplete { job.send = false }
        queue.append(job)
        effects.append(.recognize(audio))
      }
    case .recognized(let id, let text):
      guard let i = queue.firstIndex(where: { $0.id == id }), queue[i].text == nil else { break }
      if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        queue[i].text = text
      } else {
        queue.remove(at: i)
      }
    case .spokenSend(let id, let time):
      guard let job = queue.first, job.id == id, job.pasting else { break }
      queue.removeFirst()
      guard let field, job.field == field, !job.incomplete, (0..<1000).contains(now - time),
        lastLink.map({ time - $0 >= 400 || job.send }) ?? true,
        capture.map({ $0.field == field }) ?? true,
        queue.last.map({ $0.field == field }) ?? true else {
        effects.append(.savedOnly(id))
        break
      }
      lastLink = time
      send(field, idle: true, &effects)
    case .commandFinished(let id):
      guard queue.first?.id == id, queue.first?.pasting == true else { break }
      queue.removeFirst()
    case .pasted(let id, let result):
      guard let job = queue.first, job.id == id, job.pasting else { break }
      queue.removeFirst()
      if result == .blocked {
        effects.append(.savedOnly(id))
      } else if job.send, !job.incomplete, let target = job.field,
        target == field
      {
        if result == .verified || result == .taken, !preferences.askFirst.contains(target.bundleID) {
          effects.append(.enter(id, target))
        } else if queue.isEmpty && capture == nil {
          awaitingLink = true
          effects.append(.confirm(id))
        }
      }
    case .lostFocus, .sleep:
      awaitingLink = false
      capture?.field = nil
      for i in queue.indices { queue[i].field = nil }
      if case .sleep = event { close(nil, &effects) }
    case .interrupted(let id):
      if capture?.id == id {
        capture?.incomplete = true
        close(field, &effects)
      }
    case .tick:
      if capture != nil && now - started >= 300000 { close(field, &effects) }
    }
    while let job = queue.first, let text = job.text, !job.pasting {
      if now < job.earliest {
        effects.append(.wait(job.earliest - now))
        break
      }
      guard let target = job.field, target == field else {
        effects.append(.savedOnly(job.id))
        queue.removeFirst()
        continue
      }
      queue[0].pasting = true
      effects.append(.deliver(job.id, target, text))
      break
    }
    return effects
  }

  private mutating func acceptLink(_ generation: UInt64, _ time: Int, _ now: Int) -> Bool {
    guard generation == epoch, (0..<1000).contains(now - time),
      lastLink.map({ time - $0 >= 400 }) ?? true else { return false }
    lastLink = time
    return true
  }
  public mutating func acceptsProposal(_ gesture: Gesture, at now: Int) -> Bool {
    switch gesture {
    case .press, .toggle: return true
    case .orange(let generation, let time): return generation == epoch && (0..<1000).contains(now - time)
    case .link(let generation, let time): return acceptLink(generation, time, now)
    default: return false
    }
  }
  private mutating func begin(_ id: UUID, _ field: Field?, _ now: Int, _ effects: inout [Effect]) {
    guard let field, !preferences.excluded.contains(field.bundleID) else { return }
    awaitingLink = false
    started = now
    phase = .opening
    capture = Job(id: id, field: field)
    effects.append(.open(id))
  }
  /// The text goes where the cursor is when the user stops, like typing would. From here on,
  /// losing that field blocks the paste.
  private mutating func close(_ field: Field?, _ effects: inout [Effect]) {
    guard let job = capture, phase != .closing else { return }
    if let field, !preferences.excluded.contains(field.bundleID) { capture?.field = field }
    phase = .closing
    effects.append(.close(job.id))
  }
  private mutating func cancelBoth(_ effects: inout [Effect]) -> Bool {
    if capture != nil {
      discard(&effects)
    } else if let job = queue.last, !job.pasting {
      queue.removeLast()
      effects.append(.cancel(job.id))
    } else {
      return false
    }
    pressed = (nil, nil)
    return true
  }
  private mutating func reset() {
    capture = nil
    phase = nil
    down = nil
    provisional = false
  }
  private mutating func discard(_ effects: inout [Effect]) {
    if let job = capture { effects.append(.discard(job.id)) }
    reset()
  }
  private mutating func send(_ field: Field?, idle: Bool, _ effects: inout [Effect]) {
    if capture != nil {
      capture?.send = true
      close(field, &effects)
    } else if !queue.isEmpty {
      let i = queue.count - 1
      if !queue[i].incomplete { queue[i].send = true }
    } else if idle, let field, !preferences.excluded.contains(field.bundleID) {
      awaitingLink = false
      effects.append(.pressReturn(field))
    }
  }
}
