import Contracts
import CoreAudio
import Foundation

func check(_ status: OSStatus) throws {
  if status != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
}

let systemID = AudioObjectID(kAudioObjectSystemObject)
func address(_ selector: AudioObjectPropertySelector, input: Bool = false)
  -> AudioObjectPropertyAddress {
  AudioObjectPropertyAddress(mSelector: selector,
    mScope: input ? kAudioDevicePropertyScopeInput : kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain)
}

func property<T: BitwiseCopyable>(_ device: AudioDeviceID, _ key: AudioObjectPropertyAddress,
                                 _ initial: T) throws -> T {
  var key = key, value = initial, bytes = UInt32(MemoryLayout<T>.size)
  try check(AudioObjectGetPropertyData(device, &key, 0, nil, &bytes, &value))
  return value
}

private func label(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) throws -> String {
  var key = address(selector), result: Unmanaged<CFString>?
  var bytes = UInt32(MemoryLayout.size(ofValue: result))
  try check(AudioObjectGetPropertyData(device, &key, 0, nil, &bytes, &result))
  guard let result else { throw CocoaError(.fileReadUnknown) }
  return result.takeRetainedValue() as String
}

final class Listener {
  let id: AudioObjectID
  var key: AudioObjectPropertyAddress
  let block: AudioObjectPropertyListenerBlock
  init(_ id: AudioObjectID, _ key: AudioObjectPropertyAddress,
       _ block: @escaping AudioObjectPropertyListenerBlock) throws {
    self.id = id
    self.key = key
    self.block = block
    try check(AudioObjectAddPropertyListenerBlock(id, &self.key, .main, block))
  }
  deinit { AudioObjectRemovePropertyListenerBlock(id, &key, .main, block) }
}

public struct Microphone: Sendable, Equatable {
  public let uid, name: String
  public let isDefault: Bool
  let id: AudioDeviceID

  static func defaultID() throws -> AudioDeviceID {
    try property(systemID, address(kAudioHardwarePropertyDefaultInputDevice), AudioDeviceID(0))
  }
  static func resolve(_ uid: String?) throws -> AudioDeviceID {
    if let uid {
      guard let match = try available().first(where: { $0.uid == uid })
      else { throw CocoaError(.fileNoSuchFile) }
      return match.id
    }
    let id = try defaultID()
    guard id != 0 else { throw CocoaError(.fileNoSuchFile) }
    return id
  }
  public static func available() throws -> [Self] {
    var key = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(systemID, &key, 0, nil, &size))
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
    guard !ids.isEmpty else { return [] }
    try check(AudioObjectGetPropertyData(systemID, &key, 0, nil, &size, &ids))
    let selected = try? defaultID()
    return ids.compactMap { id in
      var streams = address(kAudioDevicePropertyStreams, input: true), bytes: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
            let uid = try? label(id, kAudioDevicePropertyDeviceUID),
            let name = try? label(id, kAudioObjectPropertyName) else { return nil }
      return Self(uid: uid, name: name, isDefault: id == selected, id: id)
    }
  }
}

@MainActor public final class MicrophoneMonitor {
  private var listeners = [Listener]()
  public init() {}
  public func observe(_ update: @escaping Sink<[Microphone]>) throws {
    listeners = try [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice].map {
      try Listener(systemID, address($0)) { _, _ in
        MainActor.assumeIsolated { update((try? Microphone.available()) ?? []) }
      }
    }
    update(try Microphone.available())
  }
  public func stop() { listeners.removeAll() }
}
