// The Checks target deliberately does not link FluidAudio. After scripts/check build,
// run this file as a separate executable from the repository root:
// b=.build/release
// swiftc -target arm64-apple-macosx26.0 -O -swift-version 6 -DSPEECH_CHECKS -I "$b/Modules" \
//   -I .build/checkouts/FluidAudio/Sources/FastClusterWrapper/include -I .build/checkouts/FluidAudio/Sources/MachTaskSelfWrapper/include \
//   SpeechHelper/{Engine,Signal,ModelIntegrity}.swift Tests/SpeechHelperTests.swift \
//   "$b"/{Contracts,FluidAudio,FastClusterWrapper,MachTaskSelfWrapper}.build/*.o -lc++ -o "$b/SpeechChecks"
// "$b/SpeechChecks" [MODEL WAV_DIRECTORY [single|sequential|parallel]]
#if SPEECH_CHECKS
  import AVFoundation
  import Contracts
  import FluidAudio
  import Foundation

  @main enum SpeechChecks {
    static let words = ["Supabase", "merge", "refactor", "README", "linter", "Swift", "Docker"]
    static func main() async throws {
      let args = CommandLine.arguments
      let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: file) }
      try unit(file)
      print("PASS signal, prefix, duration, vocabulary and manifest")
      guard args.count >= 3 else { return }
      let directory = URL(fileURLWithPath: args[1])
      let fixtures = try FileManager.default.contentsOfDirectory(
        at: URL(fileURLWithPath: args[2]), includingPropertiesForKeys: nil
      ).filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
      precondition(!fixtures.isEmpty)
      let start = ContinuousClock.now
      try ModelIntegrity.verify(directory)
      let verified = ContinuousClock.now
      let models = try AsrModels.loadLocal(
        from: directory, version: .ultra, encoderComputeUnits: .cpuAndNeuralEngine)
      let loaded = ContinuousClock.now
      let pair = try await Recognizers(models: models)
      print(
        "SHA", start.duration(to: verified), "Core ML", verified.duration(to: loaded),
        "managers", loaded.duration(to: .now), Footprint())
      let mode = args.count == 4 ? args[3] : "compare"
      let monitor = Task.detached {
        var physical = 0.0
        var neural = 0.0
        while !Task.isCancelled {
          let f = Footprint()
          physical = max(physical, f.physical)
          neural = max(neural, f.neural)
          try? await Task.sleep(for: .milliseconds(2))
        }
        print("Peak MB physical", physical, "neural", neural)
      }
      var all = [Float]()
      var differences = 0
      for fixture in fixtures {
        let raw = try wav(fixture)
        precondition(raw.count <= Signal.shortLimit)
        let x = try Signal.prepare(raw)
        precondition(!x.isEmpty)
        if mode == "compare" { all += raw + Signal.padding }
        if mode == "single" {
          _ = try await Recognizers.decode(pair.plain, x)
          continue
        }
        var expected: Transcript?
        if mode != "parallel" {
          let first = try await Recognizers.decode(pair.plain, x)
          await pair.biased.setCustomVocabulary(Recognizers.vocabulary(words))
          let second = try await Recognizers.decode(pair.biased, x)
          expected = Transcript(first, biased: second)
          if first != second { differences += 1 }
        }
        if mode != "sequential" {
          let actual = try await pair.transcribe(x, words: words, reuse: nil)
          if let expected { precondition(expected == actual) }
        }
      }
      monitor.cancel()
      await monitor.value
      print(mode, fixtures.count, "fixtures", Footprint())
      guard mode == "compare" else { return }
      print("PASS paired equality, bias changed", differences)
      while all.count < 60 * API.sampleRate { all += all }
      all = Array(all.prefix(60 * API.sampleRate))
      try all.withUnsafeBytes { try Data($0).write(to: file) }
      let id = UUID()
      let cache = BatchWindowReuseContext(maximumEntries: 32)
      for seconds in stride(from: 16, to: 60, by: 5) {
        let x = try Signal.read(Audio(id, file, seconds * API.sampleRate))
        let result = try await pair.transcribe(x, words: words, reuse: cache)
        precondition(result.biased == nil)
      }
      let final = try Signal.read(Audio(id, file, all.count))
      let before = await cache.statistics()
      let reused = try await pair.transcribe(final, words: words, reuse: cache)
      let after = await cache.statistics()
      let fresh = try await pair.transcribe(final, words: [], reuse: nil)
      precondition(reused == fresh && !fresh.plain.isEmpty && after.hits > before.hits)
      print("PASS 60 s equality, final hits", after.hits - before.hits)

      let engine = Engine()
      _ = try await engine.process(Request(model: directory))
      let request = Request(model: directory, audio: Audio(id, file, all.count), words: words)
      let partial = try await engine.process(
        Request(model: directory, audio: Audio(id, file, 31 * API.sampleRate)), final: false)
      precondition(partial == nil)
      let completed = try await engine.process(request)
      precondition(completed == fresh)
      let job = Task { try await engine.process(request) }
      try await Task.sleep(for: .milliseconds(30))
      await engine.cancel(id)
      do {
        _ = try await job.value
        fatalError("Cancelled request delivered a result")
      } catch is CancellationError {}
      let empty = try await engine.process(
        Request(model: directory, audio: Audio(UUID(), file, 0), words: words))
      precondition(empty == Transcript(""))
      print("PASS engine prefix, cancellation, empty result")
    }

    static func wav(_ url: URL) throws -> [Float] {
      let input = try AVAudioFile(forReading: url)
      precondition(
        input.processingFormat.sampleRate == 16000 && input.processingFormat.channelCount == 1)
      let buffer = AVAudioPCMBuffer(
        pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length))!
      try input.read(into: buffer)
      return Array(
        UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }

    static func unit(_ file: URL) throws {
      let terms = Recognizers.vocabulary(["ab", "a.1", "  árbol "] + (0...40).map { "word\($0)" })
      precondition(
        terms.count == 30 && terms.first?.text == "árbol" && terms.last?.text == "word28")
      precondition(terms.allSatisfy { $0.weight == 4.5 && ($0.aliases ?? []).isEmpty })
      let zeros = [Float](repeating: 0, count: 16000)
      var quiet = zeros
      for i in 2000..<12000 { quiet[i] = sin(Float(i) * 0.2) * 0.0002 }
      let prepared = try Signal.prepare(quiet)
      precondition(prepared.count == 25600 && prepared.prefix(4800) == Signal.padding[...])
      precondition(prepared.suffix(4800) == Signal.padding[...] && prepared.max()! > 0.005)
      let normal = quiet.map { $0 * 1000 }
      let unchanged = try Signal.prepare(normal)
      precondition(unchanged == Signal.padding + normal + Signal.padding)
      var sparse = zeros.map { _ in Float(0.001) }
      sparse.replaceSubrange(3200..<4480, with: normal[3200..<4480])
      let shortWord = try Signal.prepare(sparse)
      precondition(shortWord == Signal.padding + sparse + Signal.padding)
      var click = zeros
      click[100] = 1
      for empty in [zeros, click, zeros.map({ _ in Float(0.01) })] {
        let signal = try Signal.prepare(empty)
        precondition(signal.isEmpty)
      }
      try (zeros + quiet).withUnsafeBytes { try Data($0).write(to: file) }
      let prefix = try Signal.read(Audio(UUID(), file, zeros.count))
      precondition(prefix.isEmpty)
      for count in [-1, 32001, Signal.limit + 1] {
        do {
          _ = try Signal.read(Audio(UUID(), file, count))
          fatalError()
        } catch {}
      }
      let invalid = file.appendingPathExtension("model")
      try FileManager.default.createDirectory(at: invalid, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: invalid) }
      try Data("invalid".utf8).write(to: invalid.appendingPathComponent("config.json"))
      do {
        try ModelIntegrity.verify(invalid)
        fatalError()
      } catch {}
      let manifest = try String(contentsOfFile: "scripts/ultra.sha256", encoding: .utf8)
      let lines = manifest.split(separator: "\n")
      precondition(lines.count == ModelIntegrity.files.count)
      for line in lines {
        let fields = line.split(separator: " ")
        precondition(ModelIntegrity.files[String(fields[1].dropFirst(2))] == String(fields[0]))
      }
    }
  }
#endif

// Compile with -DSPEECH_WIRE_CHECKS to expose the missing v1 operations.
// A committed prefix cannot be inferred from Audio.incomplete (a final recording
// can also be interrupted), and cancellation must not require reopening the file.
#if SPEECH_WIRE_CHECKS
  import Contracts
  import Foundation

  func speechWireContract(_ speech: any Speech, audio: Audio, model: URL) async throws {
    try await speech.advance(audio)
    let prefix = Request(model: model, audio: audio, final: false)
    let cancellation = Request(model: model, cancelID: audio.id)
    precondition(!prefix.final && cancellation.cancelID == audio.id)
  }
#endif
