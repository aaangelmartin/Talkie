import ModelAssets
import Contracts
import FluidAudio
import Foundation

struct Recognizers: Sendable {
  let plain = AsrManager(config: ASRConfig(parallelChunkConcurrency: 1))
  let biased = AsrManager(config: ASRConfig(parallelChunkConcurrency: 1))

  init(models: AsrModels) async throws {
    try await plain.loadModels(models)
    try await biased.loadModels(models)
  }

  static func vocabulary(_ words: [String]) -> [CustomVocabularyTerm] {
    words.lazy.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.filter(\.isLetter).count >= 3 }
      .prefix(30).map { CustomVocabularyTerm(text: $0, weight: 4.5) }
  }

  static func decode(
    _ manager: AsrManager, _ samples: [Float],
    reuse: BatchWindowReuseContext? = nil
  ) async throws -> String {
    try Task.checkCancellation()
    var state = TdtDecoderState.make()
    return try await manager.transcribe(
      samples, decoderState: &state, language: .spanish, reuse: reuse
    ).text
  }

  func transcribe(_ samples: [Float], words: [String], reuse: BatchWindowReuseContext?) async throws
    -> Transcript
  {
    guard !samples.isEmpty else { return Transcript("") }
    let terms = Self.vocabulary(words)
    guard !terms.isEmpty, samples.count <= Signal.shortLimit + 2 * Signal.padding.count else {
      return Transcript(try await Self.decode(plain, samples, reuse: reuse))
    }
    await biased.setCustomVocabulary(terms)
    async let first = Self.decode(plain, samples)
    async let second = Self.decode(biased, samples)
    return try await Transcript(first, biased: second)
  }
}

package actor Engine {
  package init() {}
  private var loaded: (directory: URL, recognizers: Recognizers)?
  private var growing: (id: UUID, samples: Int, context: BatchWindowReuseContext)?
  private typealias Job = Task<Transcript?, Error>
  private var tail: Job?
  private var jobs: [UUID: [UUID: Job]] = [:]

  package func cancel(_ id: UUID) {
    jobs[id]?.values.forEach { $0.cancel() }
    if growing?.id == id { growing = nil }
  }

  // An actor alone would allow vocabulary changes during a suspended decode.
  // Serialize recordings, with concurrent passes only within one recording.
  package func process(_ request: Request, final: Bool = true) async throws -> Transcript? {
    guard request.version == API.version else { throw CocoaError(.coderInvalidValue) }
    let key = UUID()
    let job = Job { [tail] in
      _ = await tail?.result
      try Task.checkCancellation()
      return try await self.run(request, final: final)
    }
    tail = job
    if let id = request.audio?.id { jobs[id, default: [:]][key] = job }
    defer {
      if tail == job { tail = nil }
      if let id = request.audio?.id {
        jobs[id]?[key] = nil
        if jobs[id]?.isEmpty == true { jobs[id] = nil }
      }
    }
    let result = try await withTaskCancellationHandler {
      try await job.value
    } onCancel: {
      job.cancel()
    }
    guard !job.isCancelled else { throw CancellationError() }
    return result
  }

  private func run(_ request: Request, final: Bool) async throws -> Transcript? {
    guard let model = request.model else {
      return request.audio == nil || !final ? nil : Transcript("Talkie")
    }
    if loaded?.directory != model {
      growing = nil
      loaded = nil
      try ModelIntegrity.verify(model)
      let models = try AsrModels.loadLocal(
        from: model, version: .ultra, encoderComputeUnits: .cpuAndNeuralEngine)
      loaded = (model, try await Recognizers(models: models))
    }
    guard let audio = request.audio, let loaded else { return nil }
    try Task.checkCancellation()
    let previous = growing?.id == audio.id ? growing : nil
    if !final {
      guard audio.samples > Signal.shortLimit, audio.samples > (previous?.samples ?? 0) else {
        return nil
      }
      if let previous, audio.samples - previous.samples < 5 * API.sampleRate { return nil }
    } else if previous != nil {
      growing = nil
    }

    let samples = try Signal.read(audio)
    var context = previous?.context
    if !final {
      let cache = context ?? BatchWindowReuseContext(maximumEntries: 32)
      growing = (audio.id, audio.samples, cache)
      context = cache
    }
    let result = try await loaded.recognizers.transcribe(
      samples, words: request.words, reuse: context)
    return final ? result : nil
  }
}
