import Contracts
import Core
import Foundation

public struct SimulatedClock: Sendable {
  public private(set) var ms = 0
  public init() {}
  public mutating func advance(_ delta: Int) { ms += delta }
}
private struct Random {
  var seed: UInt64
  mutating func next(_ bound: Int) -> Int {
    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int(seed >> 32) % bound
  }
}
private func identifier(_ value: Int) -> UUID {
  UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(value)))
}
public enum Sequences {
  public static func run(_ count: Int = 10000) {
    let field = Field(1, identifier(0), "editor")
    let file = URL(fileURLWithPath: "/virtual/fixture.pcm")
    var preferences = Preferences()
    preferences.autoSend = ["editor"]
    var total = 0
    for seed in 1...count {
      var random = Random(seed: UInt64(seed))
      var clock = SimulatedClock()
      var machine = Coordinator(preferences)
      var cancelled = Set<UUID>()
      var delivered = Set<UUID>()
      var sent = Set<UUID>()
      var lost = Set<UUID>()
      var partial = Set<UUID>()
      var order = [UUID]()
      var stale = [UUID]()
      var last = -1
      _ = machine.handle(.gesture(.connected(1)), at: 0, field: field, nextID: identifier(0))
      for step in 1...96 {
        clock.advance(random.next(600))
        let id = identifier(step)
        let active = machine.capture?.id ?? id
        let pending = machine.queue.map(\.id)
        let selected = pending.isEmpty ? id : pending[random.next(pending.count)]
        let event: Event
        switch random.next(24) {
        case 0, 1: event = .gesture(.toggle)
        case 2, 3: event = .gesture(.orange(epoch: 1, ms: clock.ms))
        case 4: event = .gesture(.link(epoch: 1, ms: clock.ms))
        case 5: event = .gesture(.press)
        case 6: event = .gesture(.release)
        case 7: event = .gesture(.chord)
        case 8, 9: event = .gesture(.cancel)
        case 10: event = .gesture(.send)
        case 11:
          event = .interrupted(active)
          if machine.capture != nil { partial.insert(active) }
        case 12, 13:
          lost.formUnion(pending)
          if machine.capture != nil { lost.insert(active) }
          event = step.isMultiple(of: 2) ? .sleep : .lostFocus
        case 14: event = .opened(active)
        case 15...17:
          event = .closed(active, Audio(active, file, 16000))
        case 18...20: event = .recognized(selected, "sample")
        case 21: event = .recognized(stale.last ?? id, "late")
        default: event = .pasted(pending.first ?? id, .verified)
        }
        let effects = machine.handle(event, at: clock.ms, field: field, nextID: id)
        for effect in effects {
          let job: UUID
          switch effect {
          case .open(let value):
            job = value
            order.append(job)
          case .close(let value):
            job = value
            // Stopping chooses the field again. Sleep does not.
            if case .sleep = event {} else { lost.remove(job) }
          case .savedOnly(let value), .confirm(let value): job = value
          case .recognize(let audio): job = audio.id
          case .discard(let value), .cancel(let value):
            precondition(cancelled.insert(value).inserted, "seed \(seed)")
            stale.append(value)
            continue
          case .deliver(let value, let target, _):
            job = value
            let index = order.firstIndex(of: job)!
            precondition(
              index > last && target == field && !lost.contains(job)
                && delivered.insert(job).inserted, "seed \(seed)")
            last = index
            total += 1
          case .pressReturn(let target):
            guard case .gesture(.link) = event else { fatalError() }
            precondition(target == field && machine.capture == nil && pending.isEmpty)
            continue
          case .enter(let value, _):
            guard let value else {
              precondition(machine.capture == nil && pending.isEmpty)
              continue
            }
            job = value
            precondition(
              delivered.contains(job) && !partial.contains(job) && !lost.contains(job)
                && sent.insert(job).inserted, "seed \(seed)")
          }
          precondition(!cancelled.contains(job), "seed \(seed) step \(step)")
        }
        precondition((machine.phase == nil) == (machine.capture == nil))
      }
    }
    precondition(total > 0)
    print("PASS \(count) sequences, seeds 1...\(count), \(total) ordered deliveries")
  }
}
