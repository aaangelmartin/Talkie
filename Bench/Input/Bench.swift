import AVFoundation
import Capture
import Contracts
import Triggers

@main @MainActor final class Bench {
  private var orange = [Int]()
  private var activation: Int?
  private var clockMS: Int { Int(ProcessInfo.processInfo.systemUptime * 1000) }

  static func main() async throws {
    guard CommandLine.arguments.last == "--supervised",
          await AVCaptureDevice.requestAccess(for: .audio) else { return }
    let inputs = try Microphone.available()
    for (i, input) in inputs.enumerated() { print(i, input.name) }
    print("Enter Mac then DJI microphone numbers separated by a space")
    let ids = (readLine() ?? "").split(separator: " ").compactMap { Int($0) }
    guard ids.count == 2, ids[0] != ids[1], ids.allSatisfy(inputs.indices.contains) else { return }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                           attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: dir) }
    print("Temporary audio", dir.path)
    let bench = Bench()
    for backend in [DJIBackend.rfcomm, .ble] {
      for (index, id) in ids.enumerated() {
        print(backend, index == 0 ? "Mac" : "DJI")
        try await bench.run(backend, input: inputs[id], dir: dir)
      }
    }
  }

  private func wait(until condition: () -> Bool, seconds: Int) async throws -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while !condition() && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(5)) }
    return condition()
  }

  private func run(_ backend: DJIBackend, input: Microphone, dir: URL) async throws {
    let trigger = DJITrigger(backend: backend)
    let mic = DefaultRecorder(directory: dir, microphoneUID: input.uid)
    defer { trigger.stop(); mic.discard() }
    try trigger.start { [weak self] gesture in
      if case .orange(_, let ms) = gesture { self?.orange.append(ms) }
    }
    trigger.enabled = true
    var lost = 0, extra = 0
    for cycle in 1...50 {
      guard try await wait(until: { trigger.connected }, seconds: 30) else {
        print("Connection timeout. Completed cycles", cycle - 1)
        return
      }
      // Allow the first BLE telemetry notification to establish a baseline.
      if backend == .ble { try await Task.sleep(for: .seconds(2)) }
      orange.removeAll()
      activation = nil
      let previous = trigger.duplicates
      print(cycle, "Press orange to START and speak now")
      let started = try await wait(until: { !orange.isEmpty }, seconds: 5)
      if let ms = orange.first {
        do {
          try mic.start(UUID()) { [weak self] event in
            guard let self, activation == nil, case .level(_, let value) = event, value > 0 else { return }
            activation = clockMS - ms
          }
        } catch { print("Input unavailable") }
      }
      if !started { print("Start missed. Still press STOP when prompted.") }
      try await Task.sleep(for: .seconds(10))
      let beforeStop = orange.count
      print("Press orange to STOP")
      let stopped = try await wait(until: { orange.count > beforeStop }, seconds: 5)
      let audio = mic.finish()
      try await Task.sleep(for: .milliseconds(450))
      let losses = (started ? 0 : 1) + (stopped ? 0 : 1)
      let extras = max(0, orange.count - (2 - losses))
      lost += losses
      extra += extras
      var clipped = "unknown"
      if let audio {
        defer { try? FileManager.default.removeItem(at: audio.file) }
        if audio.samples > 0 { clipped = try await grade(audio) }
      }
      print("cycle", cycle, "lost", losses, "extra", extras,
            "filteredDuplicates", trigger.duplicates - previous,
            "activationMS", activation.map(String.init) ?? "unknown",
            "firstWordClipped", clipped, "incomplete", audio?.incomplete ?? true)
    }
    print("50 cycles lost", lost, "extra", extra, "filteredDuplicates", trigger.duplicates)
  }

  private func grade(_ audio: Audio) async throws -> String {
    let bytes = try Data(contentsOf: audio.file).prefix(2 * API.sampleRate * 4)
    var wav = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ n: T) {
      withUnsafeBytes(of: n.littleEndian) { wav.append(contentsOf: $0) }
    }
    append(UInt32(36 + bytes.count))
    wav.append(contentsOf: "WAVEfmt ".utf8)
    append(UInt32(16)); append(UInt16(3)); append(UInt16(1))
    append(UInt32(API.sampleRate)); append(UInt32(API.sampleRate * 4))
    append(UInt16(4)); append(UInt16(32))
    wav.append(contentsOf: "data".utf8)
    append(UInt32(bytes.count))
    wav.append(contentsOf: bytes)
    let player = try AVAudioPlayer(data: wav)
    guard player.play() else { return "unknown" }
    while player.isPlaying { try await Task.sleep(for: .milliseconds(50)) }
    print("First word clipped? y/n/u")
    let answer = await Task.detached { readLine() }.value
    guard let answer else { throw CancellationError() }
    return answer == "y" ? "yes" : answer == "n" ? "no" : "unknown"
  }
}
