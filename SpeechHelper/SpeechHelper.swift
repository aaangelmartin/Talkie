import Contracts
import FluidAudio
import Foundation
import Synchronization

private actor Engine {
  private var manager: AsrManager?
  private var loading: Task<AsrManager, Error>?
  private var directory: URL?

  func load(_ url: URL) async throws -> AsrManager {
    if let manager, url == directory { return manager }
    if let loading { return try await loading.value }
    let task = Task {
      let models = try AsrModels.loadLocal(
        from: url, version: .ultra, encoderComputeUnits: .cpuAndNeuralEngine)
      let manager = AsrManager(config: .default)
      try await manager.loadModels(models)
      return manager
    }
    loading = task
    defer { loading = nil }
    let result = try await task.value
    manager = result
    directory = url
    return result
  }

  func process(_ request: Request) async throws -> Transcript? {
    guard request.version == API.version else { throw CocoaError(.coderInvalidValue) }
    guard let model = request.model else {
      return request.audio == nil ? nil : Transcript("Talkie")
    }
    let recognizer = try await load(model)
    guard let audio = request.audio else { return nil }
    guard (1...300 * API.sampleRate).contains(audio.samples), audio.file.isFileURL else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let handle = try FileHandle(forReadingFrom: audio.file)
    defer { try? handle.close() }
    let size = audio.samples * 4
    guard let data = try handle.read(upToCount: size), data.count == size else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let padding = [Float](repeating: 0, count: 4800)
    let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    var state = TdtDecoderState.make()
    let result = try await recognizer.transcribe(
      padding + samples + padding, decoderState: &state, language: .spanish)
    return Transcript(result.text)
  }
}

private final class Service: NSObject, NSXPCListenerDelegate, SpeechWire, Sendable {
  private struct Lifetime { var active = 0, generation = 0 }
  private let lifetime = Mutex(Lifetime())
  private let engine = Engine()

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
        response.transcript = try await engine.process(request)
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
    withExtendedLifetime(delegate) { listener.resume() }
  }
}
