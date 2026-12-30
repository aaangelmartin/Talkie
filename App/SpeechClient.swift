import Contracts
import Foundation
import Synchronization

private final class Reply: Sendable {
  private let pending: Mutex<CheckedContinuation<Data, Error>?>
  init(_ pending: CheckedContinuation<Data, Error>) { self.pending = Mutex(pending) }
  func finish(_ result: Result<Data, Error>) {
    let continuation = pending.withLock { value in
      defer { value = nil }
      return value
    }
    continuation?.resume(with: result)
  }
}

actor SpeechClient: Speech {
  let model: URL?
  private var status = ModelState.idle
  private var pid: Int32 = 0
  init(model: URL?) { self.model = model }
  func state() -> ModelState {
    if status == .ready && kill(pid, 0) != 0 { status = .idle }
    return status
  }
  func prepare() async throws { _ = try await call(Request(model: model)) }
  func advance(_ audio: Audio) async throws {
    try Task.checkCancellation()
    _ = try await call(Request(model: model, audio: audio, final: false))
  }
  func cancel(_ id: UUID) async {
    tasks[id]?.cancel()
    if pid != 0 || status == .loading {
      _ = try? await exchange(JSONEncoder().encode(Request(model: nil, cancelID: id)))
    }
  }
  private var tasks = [UUID: Task<Transcript, Error>]()
  func transcribe(_ audio: Audio, words: [String]) async throws -> Transcript {
    let task = Task {
      try Task.checkCancellation()
      let response = try await call(Request(model: model, audio: audio, words: words))
      try Task.checkCancellation()
      guard let text = response.transcript else { throw CocoaError(.coderReadCorrupt) }
      return text
    }
    tasks[audio.id] = task
    defer { tasks[audio.id] = nil }
    return try await task.value
  }
  func call(_ request: Request) async throws -> Response {
    status = .loading
    let payload = try JSONEncoder().encode(request)
    do {
      let response = try await exchange(payload)
      guard !response.failed else { throw CocoaError(.fileReadCorruptFile) }
      status = .ready
      pid = response.pid
      return response
    } catch {
      status = .failed
      throw error
    }
  }
  private func exchange(_ payload: Data) async throws -> Response {
    let connection = NSXPCConnection(serviceName: API.service)
    connection.remoteObjectInterface = NSXPCInterface(with: SpeechWire.self)
    connection.resume()
    defer { connection.invalidate() }
    let data: Data = try await withCheckedThrowingContinuation { continuation in
      let result = Reply(continuation)
      guard
        let proxy = connection.remoteObjectProxyWithErrorHandler({ result.finish(.failure($0)) })
          as? SpeechWire
      else {
        result.finish(.failure(CocoaError(.xpcConnectionInvalid)))
        return
      }
      proxy.perform(payload) { result.finish(.success($0)) }
      DispatchQueue.global().asyncAfter(deadline: .now() + 90) {
        result.finish(.failure(CocoaError(.xpcConnectionInterrupted)))
      }
    }
    return try JSONDecoder().decode(Response.self, from: data)
  }
}
