import AudioToolbox
import Foundation

private func set<T>(_ unit: AudioUnit, _ property: AudioUnitPropertyID, _ scope: AudioUnitScope,
                    _ bus: UInt32, _ value: T) throws {
  try withUnsafeBytes(of: value) { bytes in
    try check(AudioUnitSetProperty(unit, property, scope, bus, bytes.baseAddress!, UInt32(bytes.count)))
  }
}
private func get<T: BitwiseCopyable>(_ unit: AudioUnit, _ property: AudioUnitPropertyID,
                                    _ scope: AudioUnitScope, _ bus: UInt32, _ initial: T) throws -> T {
  var value = initial, size = UInt32(MemoryLayout<T>.size)
  try check(AudioUnitGetProperty(unit, property, scope, bus, &value, &size))
  return value
}

final class HALInput {
  let unit: AudioUnit
  let ring: InputRing
  let rate: Double

  init(_ device: AudioDeviceID) throws {
    var description = AudioComponentDescription(componentType: kAudioUnitType_Output,
      componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
      componentFlags: 0, componentFlagsMask: 0)
    guard let component = AudioComponentFindNext(nil, &description) else {
      throw CocoaError(.fileReadUnknown)
    }
    var instance: AudioUnit?
    try check(AudioComponentInstanceNew(component, &instance))
    guard let unit = instance else { throw CocoaError(.fileReadUnknown) }
    self.unit = unit
    do {
      try set(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, UInt32(0))
      try set(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, UInt32(1))
      try set(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, device)
      let hardware = try get(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 1,
                             AudioStreamBasicDescription())
      let channels = hardware.mChannelsPerFrame
      guard (1...128).contains(channels), (8000...384000).contains(hardware.mSampleRate)
      else { throw CocoaError(.fileReadUnsupportedScheme) }
      let client = AudioStreamBasicDescription(mSampleRate: hardware.mSampleRate,
        mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked,
        mBytesPerPacket: 4 * channels, mFramesPerPacket: 1, mBytesPerFrame: 4 * channels,
        mChannelsPerFrame: channels, mBitsPerChannel: 32, mReserved: 0)
      try set(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, client)
      let actual = try get(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1,
                           AudioStreamBasicDescription())
      guard actual.mFormatID == client.mFormatID, actual.mChannelsPerFrame == channels,
            actual.mBytesPerFrame == client.mBytesPerFrame, actual.mSampleRate == client.mSampleRate,
            actual.mFormatFlags == client.mFormatFlags else { throw CocoaError(.fileReadUnknown) }
      rate = actual.mSampleRate
      let maximum = try get(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global,
                            0, UInt32(0))
      guard (1...65536).contains(maximum), maximum * channels <= 524288
      else { throw CocoaError(.fileReadUnknown) }
      ring = InputRing(unit: unit, channels: Int(channels), frames: Int(maximum),
                       slots: min(64, 4_194_304 / Int(maximum * channels)))
      let callback = AURenderCallbackStruct(inputProc: inputCallback,
        inputProcRefCon: Unmanaged.passUnretained(ring).toOpaque())
      try set(unit, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0, callback)
      try check(AudioUnitInitialize(unit))
    } catch {
      AudioComponentInstanceDispose(unit)
      throw error
    }
  }
  deinit {
    AudioOutputUnitStop(unit)
    AudioUnitUninitialize(unit)
    AudioComponentInstanceDispose(unit)
  }
}
