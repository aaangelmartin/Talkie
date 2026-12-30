import Contracts
import Foundation

enum Signal {
  static let shortLimit = 15 * API.sampleRate
  static let limit = 300 * API.sampleRate
  static let padding = [Float](repeating: 0, count: API.sampleRate * 3 / 10)

  static func read(_ audio: Audio) throws -> [Float] {
    guard (0...limit).contains(audio.samples), audio.file.isFileURL else {
      throw CocoaError(.fileReadCorruptFile)
    }
    guard audio.samples > 0 else { return [] }
    let handle = try FileHandle(forReadingFrom: audio.file)
    defer { try? handle.close() }
    let size = audio.samples * MemoryLayout<Float>.stride
    guard let data = try handle.read(upToCount: size), data.count == size else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return try prepare(data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })
  }

  static func prepare(_ samples: [Float]) throws -> [Float] {
    // Look for sustained energy above the floor, not a single click. Estimate
    // the floor before adding padding so steady background noise stays empty.
    let frame = API.sampleRate / 50
    var levels = [Float]()
    for start in stride(from: 0, to: samples.count, by: frame) {
      let block = samples[start..<min(start + frame, samples.count)]
      let power = block.reduce(Float.zero) { $0 + $1 * $1 }
      guard power.isFinite else { throw CocoaError(.fileReadCorruptFile) }
      if block.count == frame { levels.append(sqrt(power / Float(frame))) }
    }
    guard levels.count >= 3 else { return [] }
    let sorted = levels.sorted()
    let floor = max(Float(0.00003), sorted[sorted.count / 10] * 1.6)
    var run = 0
    for level in levels {
      run = level > floor ? run + 1 : 0
      if run == 3 { break }
    }
    guard run == 3 else { return [] }

    // Freeze calibration for growing recordings so cached windows stay identical.
    let calibration = levels.prefix(shortLimit / frame).sorted()
    // A short word surrounded by pauses may sit entirely above the 90th
    // percentile. Never treat its background level as the voice level.
    let level = max(calibration[calibration.count * 9 / 10], calibration[calibration.count - 3] / 3)
    let gain: Float = level > 0 && level < 0.02 ? min(30, pow(10, -24.0 / 20) / level) : 1
    var result = padding
    result.reserveCapacity(samples.count + 2 * padding.count)
    if gain == 1 {
      result += samples
    } else {
      for sample in samples { result.append(max(-1, min(1, sample * gain))) }
    }
    result += padding
    return result
  }
}
