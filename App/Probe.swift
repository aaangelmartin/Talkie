import AVFoundation
import Contracts
import Foundation
import Harness
import Persistence

enum Probe {
  static func run(_ args: [String]) async throws {
    let model = args.count > 2 ? URL(fileURLWithPath: args[2]) : nil
    let idle = args.count > 4 ? Int(args[4]) ?? 60 : 60
    guard (1...3600).contains(idle) else { throw CocoaError(.coderInvalidValue) }
    let client = SpeechClient(model: model)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".pcm")
    defer { try? FileManager.default.removeItem(at: file) }
    var count = 1
    if model != nil {
      let input = try AVAudioFile(forReading: URL(fileURLWithPath: args[3]))
      guard input.processingFormat.sampleRate == 16000, input.processingFormat.channelCount == 1,
        let buffer = AVAudioPCMBuffer(
          pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length))
      else { throw CocoaError(.fileReadCorruptFile) }
      try input.read(into: buffer)
      count = Int(buffer.frameLength)
      try Data(bytes: buffer.floatChannelData![0], count: count * 4).write(to: file)
    }
    let start = ContinuousClock.now
    let first = try await client.call(Request(model: model, idleSeconds: idle))
    print("XPC ready", start.duration(to: .now), first.pid, first.memory)
    let request = Request(model: model, audio: Audio(UUID(), file, count), idleSeconds: idle)
    let decoding = ContinuousClock.now
    let before = try await client.call(request)
    guard let text = before.transcript?.plain, !text.isEmpty, before.pid == first.pid else {
      throw CocoaError(.coderReadCorrupt)
    }
    print("Nonempty transcript", decoding.duration(to: .now), before.memory)
    if model != nil {
      let database = file.deletingPathExtension().appendingPathExtension("sqlite")
      defer { try? FileManager.default.removeItem(at: database) }
      let entry = try await languageSession(
        speech: client, store: History(database), file: file, samples: count)
      guard entry.original.plain == text else { throw CocoaError(.coderInvalidValue) }
      let short = try Data(contentsOf: file)
      guard count > 0, count <= 15 * API.sampleRate else { throw CocoaError(.fileReadCorruptFile) }
      let pair = try await client.transcribe(
        Audio(UUID(), file, count), words: ["Swift", "Docker"])
      guard pair.plain == text, pair.biased != nil else { throw CocoaError(.coderInvalidValue) }
      let stream = UUID()
      var data = Data()
      while data.count < 60 * API.sampleRate * 4 { data.append(short) }
      try data.prefix(60 * API.sampleRate * 4).write(to: file)
      for second in stride(from: 16, to: 60, by: 5) {
        try await client.advance(Audio(stream, file, second * API.sampleRate))
      }
      let ahead = try await client.transcribe(Audio(stream, file, 60 * API.sampleRate), words: [])
      let fresh = try await client.transcribe(Audio(UUID(), file, 60 * API.sampleRate), words: [])
      guard !ahead.plain.isEmpty, ahead == fresh else { throw CocoaError(.coderInvalidValue) }
      print("PASS XPC two passes and 60 s committed-prefix equality")
      try short.write(to: file)
    }
    let recovery = ContinuousClock.now
    guard kill(before.pid, SIGKILL) == 0 else { throw CocoaError(.xpcConnectionInvalid) }
    let after = try await client.call(request)
    guard after.pid != before.pid, after.transcript == before.transcript else {
      throw CocoaError(.xpcConnectionInterrupted)
    }
    print("Recovered", recovery.duration(to: .now), after.pid, after.memory)
    let timer = ContinuousClock.now
    while kill(after.pid, 0) == 0 && timer.duration(to: .now) < .seconds(idle + 5) {
      try await Task.sleep(for: .milliseconds(100))
    }
    guard kill(after.pid, 0) != 0, timer.duration(to: .now) >= .milliseconds(idle * 1000 - 100)
    else { throw CocoaError(.xpcConnectionInvalid) }
    print("Idle exit", timer.duration(to: .now))
  }
}
