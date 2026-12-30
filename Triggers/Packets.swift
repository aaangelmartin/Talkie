import Contracts
import Foundation

public enum DJIBackend: Sendable { case rfcomm, ble }

/// RFCOMM framing per MicPilot / dji-mic-button (MIT, Jerry Fane).
/// DUML telemetry per DJIMicKit (MIT, DJIMicKit Contributors).
package struct ButtonStream {
  private let backend: DJIBackend
  private let epoch: UInt64
  private var fragment = [UInt8]()
  private var firstMS = 0
  /// The microphone keeps its own recording, and its red light, with every press of orange.
  package private(set) var state: Bool?
  private var stopAsked: Int?
  private var lastOrange: Int?
  private var lastLink: Int?
  private var links = [UInt16: Int]()
  package private(set) var duplicates = 0

  package init(_ backend: DJIBackend, epoch: UInt64) {
    self.backend = backend
    self.epoch = epoch
  }

  package mutating func feed(_ data: [UInt8], epoch: UInt64, ms: Int, now: Int) -> [Gesture] {
    guard epoch == self.epoch, (0...1000).contains(now - ms) else { return [] }
    if !(0...1000).contains(now - firstMS) { fragment.removeAll() }
    let marker: UInt8 = backend == .ble ? 0x55 : 0xaa
    var events = [Gesture]()
    for byte in data {
      if fragment.isEmpty {
        guard byte == marker else { continue }
        firstMS = ms
      }
      fragment.append(byte)
      // A truncated notification can be followed by a fresh full header.
      // Keep the new frame even when it arrived across two callbacks.
      if backend == .ble, fragment.count > 4,
         fragment.suffix(4).elementsEqual([0x55, 0x30, 0x04, 0x97]) {
        fragment = Array(fragment.suffix(4))
        firstMS = ms
      }
      guard fragment.count >= 4 else { continue }
      let length: Int
      if backend == .ble {
        length = Int(fragment[1]) + (Int(fragment[2] & 3) << 8)
        guard fragment[2] >> 2 == 1, length >= 13,
          Self.crc(fragment.prefix(3), 0x77, 0x8c) == fragment[3]
        else { resync(marker, ms); continue }
      } else {
        length = 4 + (Int(fragment[1] & 15) << 8) + Int(fragment[2])
        guard fragment[1] & 0xf0 == 0x40, length >= 5 else { resync(marker, ms); continue }
      }
      guard fragment.count == length else { continue }
      let p = fragment
      fragment.removeAll(keepingCapacity: true)
      if backend == .ble {
        guard length == 48, p[9] == 0x5b, p[10] == 3, p[14] == 2,
          Self.crc(p.prefix(46), 0x3692, 0x8408) == UInt16(p[46]) | UInt16(p[47]) << 8
        else { continue }
        let recording = p[23] & 16 != 0
        if let state, state != recording { orange(&events) }
        state = recording
      } else {
        guard length == 14, p[3...6].elementsEqual([1, 128, 7, 7]), p[8] == 0x19,
          p[11] == 1, p[13] == 0xa5 else { continue }
        if p[10] == 6, p[12] <= 1 {
          let recording = p[12] == 1
          if state == recording { duplicates += 1 }
          else if recording || state != nil { orange(&events) }
          state = recording
        } else if p[10] == 15, p[12] == 1 {
          let sequence = UInt16(p[7]) << 8 | UInt16(p[9])
          links = links.filter { firstMS - $0.value < 3000 }
          guard links.updateValue(firstMS, forKey: sequence) == nil,
            lastLink.map({ firstMS - $0 >= 400 }) ?? true
          else { duplicates += 1; continue }
          lastLink = firstMS
          events.append(.link(epoch: epoch, ms: firstMS))
        }
      }
    }
    return events
  }

  /// The recording is about to end because we asked, not because somebody pressed.
  package mutating func expectStop(at ms: Int) { stopAsked = ms }
  /// "Stop your own recording", as documented by DJI-Mic-Utility (nicolasmmb) for DJI Mic 2 behind a
  /// receiver: DUML command 0x0002 with value 0, to every transmitter.
  package static func stopRecording(sequence: UInt16, target: UInt16 = 0xffff) -> [UInt8] {
    var frame: [UInt8] = [
      0x55, 22, 4, 0, 2, 0x5a, UInt8(sequence & 255), UInt8(sequence >> 8), 0x40, 0x5b, 1, 2,
      UInt8(target & 255), UInt8(target >> 8), 0, 0, 2, 0, 1, 0,
    ]
    frame[3] = UInt8(crc(frame.prefix(3), 0x77, 0x8c))
    let check = crc(frame[...], 0x3692, 0x8408)
    return frame + [UInt8(check & 255), UInt8(check >> 8)]
  }

  private mutating func resync(_ marker: UInt8, _ ms: Int) {
    fragment = Array(fragment.dropFirst().drop(while: { $0 != marker }))
    if fragment.isEmpty { firstMS = ms }
  }
  private mutating func orange(_ events: inout [Gesture]) {
    if let asked = stopAsked {
      stopAsked = nil
      if state == true, (0...1500).contains(firstMS - asked) { return }
    }
    guard lastOrange.map({ firstMS - $0 >= 400 }) ?? true else { duplicates += 1; return }
    lastOrange = firstMS
    events.append(.orange(epoch: epoch, ms: firstMS))
  }
  private static func crc(_ bytes: ArraySlice<UInt8>, _ seed: UInt16, _ polynomial: UInt16) -> UInt16 {
    var value = seed
    for byte in bytes {
      value ^= UInt16(byte)
      for _ in 0..<8 { value = (value >> 1) ^ (value & 1 == 0 ? 0 : polynomial) }
    }
    return value
  }
}
