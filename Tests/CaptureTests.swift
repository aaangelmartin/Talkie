#if INPUT_CHECKS || canImport(Capture)
import Capture
import Contracts
import Foundation

enum CaptureTests {
  static func run() throws {
    let ring = InputRing(unit: nil, channels: 1, frames: 1, slots: 2)
    for i in 1...3 { ring.push(1) { $0.pointee = Float(i); return true } }
    precondition(ring.failed.load(ordering: .acquiring))
    var prefix = [Float]()
    ring.drain { data, _ in prefix.append(data.pointee) }
    precondition(prefix == [1, 2])

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    for rate in [16000, 44100, 48000] {
      let writer = try PCMWriter(UUID(), file: dir.appendingPathComponent(String(rate)),
                                 rate: Double(rate), channels: 2, now: 0)
      let silence = [Float](repeating: 0, count: rate / 50)
      try writer.append(silence, frames: rate / 100)
      precondition(writer.level(at: 0) == nil)
      var block = silence
      for i in stride(from: 0, to: block.count, by: 2) { block[i] = 0.5 }
      for _ in 1..<25 { try writer.append(block, frames: rate / 100) }
      precondition((writer.level(at: 1) ?? 0) > 0)
      precondition(writer.level(at: 83_333_334) == nil)
      precondition(writer.level(at: 83_333_335) == 0)
      let early = try writer.commit(at: 249_999_999)
      precondition(early == nil)
      let committed = try writer.commit(at: 250_000_000)
      precondition((committed?.samples ?? 0) > 0)
      for _ in 25..<100 { try writer.append(block, frames: rate / 100) }
      let audio = writer.finish(incomplete: rate == 44100)
      precondition(audio.incomplete == (rate == 44100))
      let data = try Data(contentsOf: audio.file)
      print("PCM", rate, audio.samples)
      precondition(data.count == 4 * audio.samples && audio.samples == 16000)
      let value = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 32000, as: Float.self) }
      precondition(abs(value - 0.25) < 0.001)
    }
    var writes = 0
    let writer = try PCMWriter(UUID(), file: dir.appendingPathComponent("partial"),
                               rate: 16000, channels: 1, now: 0) { fd, data, count in
      writes += 1
      if writes == 1 { return Darwin.write(fd, data, min(count, 43)) }
      errno = ENOSPC
      return -1
    }
    try writer.append([Float](repeating: 1, count: 1000), frames: 1000)
    do {
      _ = try writer.commit(at: 250_000_000)
      preconditionFailure()
    } catch {}
    let audio = writer.finish(incomplete: false)
    let bytes = try Data(contentsOf: audio.file)
    precondition(audio.incomplete && bytes.count == 40 && audio.samples == 10)
    print("PASS capture")
  }
}
#endif

#if INPUT_CHECKS
@main @MainActor enum InputChecks {
  static func main() throws {
    try TriggersTests.run()
    try CaptureTests.run()
  }
}
#endif
