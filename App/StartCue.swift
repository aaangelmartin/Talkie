import AppKit
import CoreAudio

// Never change system output or play into a Bluetooth microphone.
@MainActor enum StartCue {
  static func play() {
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
      guard let sound = NSSound(named: "Tink") else { return }
      sound.playbackDeviceIdentifier = identifier
      if sound.playbackDeviceIdentifier == identifier { sound.play() }
      return
    }
  }
}
