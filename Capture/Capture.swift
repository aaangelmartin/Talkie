import AVFoundation
import Contracts
import Synchronization

private final class Writer: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, Sendable {
  struct State { var samples = 0, failed = false, closed = false }
  let state = Mutex(State())
  let id: UUID, file: URL, handle: FileHandle, emit: Sink<RecordingEvent>
  init(_ id: UUID, _ file: URL, _ emit: @escaping Sink<RecordingEvent>) throws {
    self.id = id
    self.file = file
    self.emit = emit
    try Data().write(to: file, options: .withoutOverwriting)
    handle = try FileHandle(forWritingTo: file)
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    state.withLock { state in
      guard !state.closed && !state.failed else { return }
      do {
        guard let block = sampleBuffer.dataBuffer else { throw CocoaError(.fileReadCorruptFile) }
        let length = CMBlockBufferGetDataLength(block)
        guard length > 0, length == sampleBuffer.numSamples * 4 else {
          throw CocoaError(.fileReadCorruptFile)
        }
        var data = Data(count: length)
        let result = data.withUnsafeMutableBytes {
          CMBlockBufferCopyDataBytes(
            block, atOffset: 0, dataLength: length, destination: $0.baseAddress!)
        }
        guard result == noErr else { throw CocoaError(.fileReadCorruptFile) }
        try handle.write(contentsOf: data)
        state.samples += length / 4
        let peak = data.withUnsafeBytes {
          $0.bindMemory(to: Float.self).reduce(Float.zero) { max($0, abs($1)) }
        }
        let audio = Audio(id, file, state.samples)
        Task { @MainActor [emit, id] in
          emit(.level(id, peak))
          emit(.committed(audio))
        }
      } catch {
        state.failed = true
        Task { @MainActor [emit, id] in emit(.interrupted(id)) }
      }
    }
  }
  func finish() -> Audio {
    state.withLock { state in
      state.closed = true
      do { try handle.close() } catch { state.failed = true }
      return Audio(id, file, state.samples, incomplete: state.failed)
    }
  }
}

@MainActor public final class DefaultRecorder: Recorder {
  private let directory: URL
  private var session: AVCaptureSession?
  private var writer: Writer?
  private var observers = [NSObjectProtocol]()
  private let queue = DispatchQueue(label: "Talkie.PCM")
  public init(directory: URL) { self.directory = directory }
  public func start(_ id: UUID, emit: @escaping Sink<RecordingEvent>) throws {
    guard session == nil, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
      let device = AVCaptureDevice.default(for: .audio)
    else { throw CocoaError(.fileReadNoPermission) }
    let input = try AVCaptureDeviceInput(device: device)
    let session = AVCaptureSession()
    let output = AVCaptureAudioDataOutput()
    guard session.canAddInput(input) else { throw CocoaError(.fileReadUnknown) }
    session.addInput(input)
    guard session.canAddOutput(output) else { throw CocoaError(.fileReadUnknown) }
    session.addOutput(output)
    output.audioSettings = [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: API.sampleRate,
      AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ]
    let writer = try Writer(id, directory.appendingPathComponent(id.uuidString + ".pcm"), emit)
    output.setSampleBufferDelegate(writer, queue: queue)
    self.writer = writer
    self.session = session
    for (name, object) in [
      (AVCaptureDevice.wasDisconnectedNotification, device as NSObject),
      (AVCaptureSession.runtimeErrorNotification, session as NSObject),
    ] {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { _ in
          Task { @MainActor in emit(.interrupted(id)) }
        })
    }
    session.startRunning()
    if !session.isRunning {
      discard()
      throw CocoaError(.fileReadUnknown)
    }
  }
  public func finish() -> Audio? {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    session?.stopRunning()
    session = nil
    queue.sync {}
    defer { writer = nil }
    return writer?.finish()
  }
  public func discard() {
    if let file = finish()?.file { try? FileManager.default.removeItem(at: file) }
  }
}
