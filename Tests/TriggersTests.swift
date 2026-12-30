#if INPUT_CHECKS || canImport(Triggers)
import ApplicationServices
import Contracts
import Triggers

@MainActor enum TriggersTests {
  static func routingTests() {
    let right = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 16)
    var router=KeyRouting()
    for code:Int64 in [36,76,53,8,9,0] {
      let event=router.route(.keyDown,code,[])
      precondition(!event.swallow && event.gesture == nil)
    }
    _=router.route(.flagsChanged,54,right)
    let early=router.route(.keyDown,36,right)
    precondition(!early.swallow && early.gesture != .send)
    router.begin(active:true)
    for code:Int64 in [8,9,7,0,1,6,48] {
      _=router.route(.flagsChanged,54,right)
      let chord=router.route(.keyDown,code,right)
      precondition(!chord.swallow && chord.gesture == .chord)
      precondition(!router.route(.keyUp,code,right).swallow)
    }
    _=router.route(.flagsChanged,54,right)
    precondition(!router.route(.keyDown,36,right.union(.maskShift)).swallow)
    precondition(!router.route(.keyDown,36,[]).swallow)
    for code:Int64 in [36,76] {
      _=router.route(.flagsChanged,54,right)
      let send=router.route(.keyDown,code,right)
      precondition(send.swallow && send.gesture == .send)
      let repeatKey=router.route(.keyDown,code,right,repeated:true)
      precondition(repeatKey.swallow && repeatKey.gesture == nil)
      precondition(router.route(.keyUp,code,right).swallow)
      precondition(!router.route(.keyDown,code,[]).swallow)
    }
    _=router.route(.flagsChanged,54,right)
    let heldEsc=router.route(.keyDown,53,right)
    precondition(heldEsc.swallow && heldEsc.gesture == .cancel)
    precondition(router.route(.keyUp,53,right).swallow)
    precondition(!router.route(.keyDown,53,[.maskCommand,.maskAlternate]).swallow)
    let esc=router.route(.keyDown,53,[])
    precondition(esc.swallow && esc.gesture == .cancel)
    router.end()
    precondition(router.state == .idle && !router.route(.keyDown,53,[]).swallow)
    for reason:CGEventType in [.tapDisabledByTimeout,.tapDisabledByUserInput] {
      router.begin(active:true)
      _=router.route(.flagsChanged,54,right)
      let interruption=router.route(reason,0,[])
      precondition(!interruption.swallow && interruption.gesture == .release)
      router.begin(active:true)
      precondition(router.state == .unavailable)
      _=router.route(.flagsChanged,54,right)
      let fallback=router.route(.keyDown,36,right)
      precondition(!fallback.swallow && fallback.gesture != .send)
      router.end()
    }
    router.begin(active:false)
    _=router.route(.flagsChanged,54,right)
    let unavailable=router.route(.keyDown,36,right)
    precondition(router.state == .unavailable && !unavailable.swallow && unavailable.gesture != .send)
    print("PASS idle, live, repeating and disabled shortcut routing")
  }

  static func run() throws {
    routingTests()
    let trigger = DJITrigger()
    try trigger.start { _ in preconditionFailure() }
    precondition(!trigger.enabled && !trigger.connected)
    trigger.stop()

    var keys = KeyGesture()
    let right = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 16)
    func key(_ type: CGEventType, _ code: Int64, _ flags: CGEventFlags = [],
             _ pending: Bool = false, binding: Int64 = 54) -> Gesture? {
      keys.receive(type, code, flags, repeated: false, key: binding, pending: pending)
    }
    precondition(key(.keyDown, 53) == nil)
    precondition(key(.flagsChanged, 54, right.union(.maskShift)) == nil)
    precondition(key(.flagsChanged, 54, right) == .press)
    precondition(key(.keyDown, 8, right) == .chord)
    precondition(key(.flagsChanged, 54) == nil)
    precondition(key(.flagsChanged, 54, right) == .press)
    precondition(key(.tapDisabledByTimeout, 0) == .chord)
    precondition(key(.flagsChanged, 54, right) == .press)
    precondition(key(.keyDown, 36, right, true) == .send)
    precondition(key(.keyDown, 53, [], true) == .cancel)
    precondition(key(.keyDown, 50, binding: 50) == .press)
    precondition(key(.keyUp, 50, binding: 50) == .release)

    // Two telemetry notifications from DJIMicKit, capture 20261211, MIT.
    // Copyright (c) 2026 DJIMicKit Contributors. No device-info frames.
    func hex(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } }
    let idle = hex("55 30 04 97 3a 02 9d a5 00 5b 03 03 20 00 02 00 00 00 00 1a 90 29 04 01 00 78 00 00 3d 02 3c 02 e0 00 19 01 01 00 00 00 00 03 00 03 00 00 6e ac")
    let rec = hex("55 30 04 97 3a 02 72 d5 00 5b 03 03 20 00 02 00 00 00 00 1a 90 29 04 11 00 78 00 00 3d 02 3c 02 e0 00 19 01 01 00 00 00 00 03 00 03 00 00 da e6")
    var stream = ButtonStream(.ble, epoch: 2)
    func feed(_ bytes: [UInt8], _ ms: Int, epoch: UInt64 = 2, delay: Int = 0) -> [Gesture] {
      stream.feed(bytes, epoch: epoch, ms: ms, now: ms + delay)
    }
    precondition(feed(idle, 1).isEmpty)
    var broken = rec
    broken[32] ^= 1
    precondition(feed(broken, 2).isEmpty)
    precondition(feed(Array(rec.prefix(20)), 3).isEmpty)
    precondition(feed(Array(rec.dropFirst(20)) + rec, 4) == [.orange(epoch: 2, ms: 3)])
    precondition(feed(idle, 403) == [.orange(epoch: 2, ms: 403)])

    precondition(feed(Array(rec.prefix(20)), 450).isEmpty)
    precondition(feed(rec, 900) == [.orange(epoch: 2, ms: 900)])

    // Constructed from the MicPilot channel 12 layout.
    // The stop we ask for is not a press, but the next change is.
    let ask = ButtonStream.stopRecording(sequence: 0x0201)
    precondition(ask.count == 22 && ask[3] == 0xfc && ask[6...7].elementsEqual([1, 2]) && ask[16...19].elementsEqual([2, 0, 1, 0]))
    func orange(_ on: UInt8, _ n: UInt8) -> [UInt8] { [0xaa, 0x40, 10, 1, 128, 7, 7, n, 0x19, n, 6, 1, on, 0xa5] }
    var light = ButtonStream(.rfcomm, epoch: 2)
    precondition(light.feed(orange(1, 1), epoch: 2, ms: 1000, now: 1000).count == 1 && light.state == true)
    light.expectStop(at: 5000)
    precondition(light.feed(orange(0, 2), epoch: 2, ms: 5200, now: 5200).isEmpty && light.state == false)
    precondition(light.feed(orange(1, 3), epoch: 2, ms: 7000, now: 7000).count == 1)
    precondition(light.feed(orange(0, 4), epoch: 2, ms: 9000, now: 9000).count == 1)
    stream = ButtonStream(.rfcomm, epoch: 2)
    let link = hex("aa 40 0a 01 80 07 07 34 19 12 0f 01 01 a5")
    let start = hex("aa 40 0a 01 80 07 07 35 19 13 06 01 01 a5")
    precondition(feed(link, 0, epoch: 1).isEmpty)
    precondition(feed(link, 0, delay: 1001).isEmpty)
    precondition(feed(Array(link.prefix(6)), 0).isEmpty)
    precondition(feed(Array(link.dropFirst(6)), 1001).isEmpty)
    precondition(feed(Array(link.dropLast()) + [0], 1002).isEmpty)
    precondition(feed([0, 1] + link + link, 1003) == [.link(epoch: 2, ms: 1003)])
    precondition(feed(start + start, 1004) == [.orange(epoch: 2, ms: 1004)])
    var next = link
    next[7] += 1
    precondition(feed(next, 1402).isEmpty)
    precondition(stream.duplicates == 3)
    print("PASS keyboard and DJI")
  }
}
#endif
