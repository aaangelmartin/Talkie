import SpeechEngine
import Contracts
import Foundation
import Synchronization

private final class Service: NSObject, NSXPCListenerDelegate, SpeechWire, Sendable {
  private struct Lifetime { var active = 0, generation = 0 }
  private let lifetime = Mutex(Lifetime())
  private let engine = Engine()

  func relievePressure() {
    lifetime.withLock { state in
      if state.active == 0 { exit(0) }
    }
  }

  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    connection.exportedInterface = NSXPCInterface(with: SpeechWire.self)
    connection.exportedObject = self
    connection.resume()
    return true
  }

  func perform(_ data: Data, reply: @escaping @Sendable (Data) -> Void) {
    lifetime.withLock {
      $0.active += 1
      $0.generation += 1
    }
    Task {
      var response = Response()
      var timeout = 60
      do {
        let request = try JSONDecoder().decode(Request.self, from: data)
        timeout = max(1, request.idleSeconds)
        guard request.version == API.version else { throw CocoaError(.coderInvalidValue) }
        if let id=request.cancelID { await engine.cancel(id) }
        else { response.transcript = try await engine.process(request, final:request.final) }
      } catch { response.failed = true }
      response.memory = Footprint()
      reply((try? JSONEncoder().encode(response)) ?? Data())
      let generation = lifetime.withLock { state -> Int? in
        state.active -= 1
        return state.active == 0 ? state.generation : nil
      }
      guard let generation else { return }
      try? await Task.sleep(for: .seconds(timeout), tolerance: .zero)
      lifetime.withLock { state in
        if state.active == 0 && state.generation == generation { exit(0) }
      }
    }
  }
}

@main enum Helper {
  static func main() {
    let delegate = Service()
    let listener = NSXPCListener.service()
    listener.delegate = delegate
    let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical])
    pressure.setEventHandler { delegate.relievePressure() }
    pressure.resume()
    withExtendedLifetime((delegate, pressure)) { listener.resume() }
  }
}
