import AppKit
import Contracts
import CoreAudio

// Never change system output or play into a Bluetooth microphone.
@MainActor enum StartCue {
  private static var current: NSSound?
  private static func wave(_ tone: Tone) -> Data {
    let samples = tone.samples()
    var bytes = Data("RIFF".utf8)
    func write<T: FixedWidthInteger>(_ number: T) {
      withUnsafeBytes(of: number.littleEndian) { bytes.append(contentsOf: $0) }
    }
    write(UInt32(36 + samples.count * 2))
    bytes.append(contentsOf: "WAVEfmt ".utf8)
    write(UInt32(16))
    write(UInt16(1))
    write(UInt16(1))
    write(UInt32(48000))
    write(UInt32(96000))
    write(UInt16(2))
    write(UInt16(16))
    bytes.append(contentsOf: "data".utf8)
    write(UInt32(samples.count * 2))
    samples.withUnsafeBytes { bytes.append(contentsOf: $0) }
    return bytes
  }
  static func play(_ tone: Tone) {
    var key = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr, size > 0 else {
      return
    }
    var devices = [AudioDeviceID](
      repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
    guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &devices) == noErr else { return }
    for device in devices {
      key.mSelector = kAudioDevicePropertyTransportType
      key.mScope = kAudioObjectPropertyScopeGlobal
      var transport: UInt32 = 0
      size = 4
      guard AudioObjectGetPropertyData(device, &key, 0, nil, &size, &transport) == noErr,
        transport == kAudioDeviceTransportTypeBuiltIn
      else { continue }
      key.mSelector = kAudioDevicePropertyStreams
      key.mScope = kAudioDevicePropertyScopeOutput
      guard AudioObjectGetPropertyDataSize(device, &key, 0, nil, &size) == noErr, size > 0 else {
        continue
      }
      key.mSelector = kAudioDevicePropertyDeviceUID
      key.mScope = kAudioObjectPropertyScopeGlobal
      var uid: Unmanaged<CFString>?
      size = UInt32(MemoryLayout.size(ofValue: uid))
      guard AudioObjectGetPropertyData(device, &key, 0, nil, &size, &uid) == noErr, let uid else {
        continue
      }
      let identifier = uid.takeRetainedValue() as String
      guard let sound = NSSound(data: wave(tone)) else { return }
      sound.playbackDeviceIdentifier = identifier
      if sound.playbackDeviceIdentifier == identifier { current = sound; sound.play() }
      return
    }
  }
}
