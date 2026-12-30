import AVFoundation
import Contracts

// All mutable state belongs to the drain queue, including the converter's filter history.
package final class PCMWriter {
  let id: UUID, file: URL
  private let descriptor: Int32
  private let converter: AVAudioConverter
  private let channels: Int
  private var pending = [Float]()
  private var samples = 0
  private var peak: Float = 0
  private var lastLevel: UInt64?
  private var lastCommit: UInt64
  private var diskFailed = false
  private let writeBytes: (Int32, UnsafeRawPointer, Int) -> Int
  package init(_ id: UUID, file: URL, rate: Double, channels: Int,
               now: UInt64, writeBytes: @escaping (Int32, UnsafeRawPointer, Int) -> Int = Darwin.write)
    throws {
    guard let source = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
          let target = AVAudioFormat(standardFormatWithSampleRate: Double(API.sampleRate), channels: 1),
          let converter = AVAudioConverter(from: source, to: target)
    else { throw CocoaError(.fileReadUnsupportedScheme) }
    self.converter = converter
    self.id = id
    self.channels = channels
    self.file = file
    self.writeBytes = writeBytes
    lastCommit = now
    descriptor = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
    guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
  }
  package func append(_ data: UnsafePointer<Float>, frames: Int) throws {
    guard let source = AVAudioPCMBuffer(pcmFormat: converter.inputFormat,
                                        frameCapacity: AVAudioFrameCount(frames))
    else { throw CocoaError(.fileReadUnknown) }
    source.frameLength = AVAudioFrameCount(frames)
    let mono = source.floatChannelData![0]
    for i in 0..<frames {
      var sum: Float = 0
      for c in 0..<channels { sum += data[i * channels + c] }
      guard sum.isFinite else { throw CocoaError(.fileReadCorruptFile) }
      mono[i] = sum / Float(channels)
    }
    try convert(source)
  }
  private final class Input: @unchecked Sendable {
    // AVAudioConverter invokes this provider synchronously, on this queue.
    var buffer: AVAudioPCMBuffer?
    init(_ buffer: AVAudioPCMBuffer?) { self.buffer = buffer }
  }
  private func convert(_ source: AVAudioPCMBuffer?) throws {
    let provider = Input(source)
    let ending = source == nil
    let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
    let capacity = AVAudioFrameCount(ceil(Double(source?.frameLength ?? 0) * ratio)) + 512
    guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
    else { throw CocoaError(.fileReadUnknown) }
    while true {
      var error: NSError?
      let status = converter.convert(to: output, error: &error) { _, flag in
        if let input = provider.buffer {
          provider.buffer = nil
          flag.pointee = .haveData
          return input
        }
        flag.pointee = ending ? .endOfStream : .noDataNow
        return nil
      }
      if let error { throw error }
      guard status != .error else { throw CocoaError(.fileReadUnknown) }
      let floats = UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength))
      for sample in floats { peak = max(peak, abs(sample)) }
      pending.append(contentsOf: floats)
      if status != .haveData || floats.isEmpty { break }
    }
  }

  // The first level doubles as readiness. Digital silence must never arm it.
  package func level(at now: UInt64) -> Float? {
    guard lastLevel.map({ now - $0 >= 83_333_334 }) ?? (peak > 0) else { return nil }
    lastLevel = now
    defer { peak = 0 }
    return min(1, peak)
  }
  package func commit(at now: UInt64, force: Bool = false) throws -> Audio? {
    guard !diskFailed, !pending.isEmpty, force || now - lastCommit >= 250_000_000 else { return nil }
    lastCommit = now
    var offset = 0
    do {
      try pending.withUnsafeBytes { bytes in
        while offset < bytes.count {
          let count = writeBytes(descriptor, bytes.baseAddress! + offset, bytes.count - offset)
          if count < 0 && errno == EINTR { continue }
          guard count > 0 else { throw CocoaError(.fileWriteOutOfSpace) }
          offset += count
        }
      }
      samples += offset / 4
      pending.removeAll(keepingCapacity: true)
      guard fsync(descriptor) == 0 else { throw CocoaError(.fileWriteUnknown) }
      return Audio(id, file, samples)
    } catch {
      diskFailed = true
      if !pending.isEmpty { samples += offset / 4 }
      _ = ftruncate(descriptor, off_t(samples * 4))
      throw error
    }
  }
  package func finish(incomplete: Bool) -> Audio {
    var failed = incomplete || diskFailed
    do { try convert(nil) } catch { failed = true }
    do { _ = try commit(at: 0, force: true) } catch { failed = true }
    if close(descriptor) != 0 { failed = true }
    return Audio(id, file, samples, incomplete: failed || lastLevel == nil && peak == 0)
  }
}
