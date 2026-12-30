import AudioToolbox
import Synchronization

// Single HAL producer and single serial consumer. Release publishes the entire slot.
// HAL renders directly into pre-touched memory. No locks, dispatch, conversion or file I/O.
package final class InputRing: @unchecked Sendable {
  let unit: AudioUnit?
  let channels, frames, slots: Int
  private let storage: UnsafeMutablePointer<Float>
  private let lengths: UnsafeMutablePointer<Int>
  private let read = Atomic<Int>(0), written = Atomic<Int>(0)
  package let failed = Atomic<Bool>(false)

  package init(unit: AudioUnit?, channels: Int, frames: Int, slots: Int = 64) {
    self.unit = unit
    self.channels = channels
    self.frames = frames
    self.slots = slots
    storage = .allocate(capacity: channels * frames * slots)
    storage.initialize(repeating: 0, count: channels * frames * slots)
    lengths = .allocate(capacity: slots)
    lengths.initialize(repeating: 0, count: slots)
  }
  deinit { storage.deallocate(); lengths.deallocate() }

  package func push(_ count: Int, render: (UnsafeMutablePointer<Float>) -> Bool) {
    let tail = written.load(ordering: .relaxed)
    guard !failed.load(ordering: .relaxed), count > 0, count <= frames,
          tail - read.load(ordering: .acquiring) < slots,
          render(storage + (tail % slots) * frames * channels)
    else { failed.store(true, ordering: .releasing); return }
    lengths[tail % slots] = count
    written.store(tail + 1, ordering: .releasing)
  }
  package func drain(_ consume: (UnsafePointer<Float>, Int) throws -> Void) rethrows {
    let limit = written.load(ordering: .acquiring)
    var head = read.load(ordering: .relaxed)
    while head < limit {
      try consume(UnsafePointer(storage + (head % slots) * frames * channels), lengths[head % slots])
      head += 1
      read.store(head, ordering: .releasing)
    }
  }
}

let inputCallback: AURenderCallback = { context, flags, time, bus, frames, _ in
  let ring = Unmanaged<InputRing>.fromOpaque(context).takeUnretainedValue()
  if frames == 0 { return noErr }
  ring.push(Int(frames)) { destination in
    let channels = UInt32(ring.channels)
    var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
      mNumberChannels: channels, mDataByteSize: frames * channels * 4, mData: destination))
    return AudioUnitRender(ring.unit!, flags, time, bus, frames, &list) == noErr
  }
  return noErr
}
