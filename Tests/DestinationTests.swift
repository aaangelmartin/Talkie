#if DESTINATION_FIXTURES
  @testable import Destination
  import Contracts
  import Foundation

  @MainActor private final class FakeBoard: Clipboard {
    var items = [["text": "first", "html": "<i>first</i>"], ["file": "second"]]
    var count = 0
    var read = false
    var denied = false
    var restores = 0
    var offered: (() -> Void)?
    var saved: (() -> Void)?

    func save() -> (@MainActor () -> Void)? {
      saved?()
      guard !denied else { return nil }
      let copy = items
      return {
        self.items = copy
        self.count += 1
        self.restores += 1
      }
    }

    func offer(_ text: String, rollback: (@MainActor () -> Void)?) -> Offer? {
      count += 1
      read = false
      items = [["text": text]]
      let generation = count
      offered?()
      return Offer(count: generation) { self.read }
    }
  }

  @MainActor private final class FakeTree: EditorAccess {
    let board = FakeBoard()
    var changed: Sink<Void>?
    var field = Field(5, UUID(), "fixture")
    var value = EditorState(value: "🌊 cat cat", selection: NSRange(location: 3, length: 3))
    var readable = true
    var secure = false
    var keys = [UInt16]()
    var reads = 0
    var loseOnRead = 0
    var dispatched: (() -> Void)?
    var pending: EditorState?
    // Paste cases that wait for a delayed app raise this: a loaded CI machine can overrun 100 ms.
    var timeout = Duration.milliseconds(100)
    lazy var destination = FocusedDestination(editor: self, board: board, timeout: timeout, grace: .milliseconds(40))

    func loseFocus() {
      field = Field(field.pid, UUID(), field.bundleID)
      changed?(())
    }
    func current() -> Field? {
      reads += 1
      if reads == loseOnRead { loseFocus() }
      return secure ? nil : field
    }
    func context(_ field: Field) async -> Context { Context() }
    func state(_ field: Field) -> EditorState? {
      guard readable, current() == field else { return nil }
      return value
    }
    func remove(_ range: NSRange, from original: EditorState, in field: Field) -> Bool {
      guard state(field) == original else { return false }
      value = EditorState(value: value.value, selection: range).replacing(with: "")!
      return true
    }
    func post(_ key: UInt16, to field: Field) -> Bool {
      guard current() == field else { return false }
      keys.append(key)
      if key == 9 {
        pending = value.replacing(with: board.items[0]["text"]!)
        if let dispatched { dispatched() } else { consume() }
      }
      return true
    }
    func consume() {
      board.read = true
      value = pending!
    }
    func paste(_ text: String = "bat") async -> Paste {
      await destination.paste(text, into: field)
    }
  }

  @MainActor enum DestinationTests {
    static func main() async {
      precondition(
        Reader.nearbyRange(count: 5000, cursor: 9, terminal: true)
          == NSRange(location: 1000, length: 4000))
      precondition(
        Reader.nearbyRange(count: 5000, cursor: 2000, terminal: false)
          == NSRange(location: 976, length: 2048))
      let physical = FakeTree()
      let old = physical.field
      physical.destination.pressReturn(in: old)
      physical.secure = true
      physical.destination.pressReturn(in: old)
      physical.secure = false
      physical.loseFocus()
      physical.destination.pressReturn(in: old)
      precondition(physical.keys == [36])
      let deletion = FakeTree()
      _ = await deletion.paste()
      precondition(deletion.destination.deleteLast(in: deletion.field))
      precondition(deletion.value.value == "🌊  cat" && !deletion.destination.deleteLast(in: deletion.field))
      _ = await deletion.paste()
      deletion.value = EditorState(value: "changed", selection: NSRange(location: 0, length: 0))
      precondition(!deletion.destination.deleteLast(in: deletion.field))
      let normal = FakeTree()
      let saved = normal.board.items
      let first = await normal.paste()
      precondition(first == .verified && normal.board.items == saved && normal.board.restores == 1)
      normal.destination.enter(normal.field)
      normal.destination.enter(normal.field)
      precondition(normal.keys == [9, 36])
      let steps = normal.reads
      for step in 1...steps {
        let tree = FakeTree()
        let field = tree.field
        tree.loseOnRead = step
        _ = await tree.paste()
        tree.destination.enter(field)
        precondition(!tree.keys.contains(36))
      }
      for duringOffer in [true, false] {
        let tree = FakeTree()
        if duringOffer {
          tree.board.offered = { [unowned tree] in tree.secure = true }
        } else {
          tree.board.saved = { [unowned tree] in tree.secure = true }
        }
        let result = await tree.paste()
        precondition(result == .blocked && tree.keys.isEmpty)
      }
      let lost = FakeTree()
      let oldField = lost.field
      lost.loseFocus()
      let back = await lost.destination.paste("bat", into: oldField)
      precondition(back == .blocked && lost.keys.isEmpty)
      let afterPost = FakeTree()
      afterPost.dispatched = { [unowned afterPost] in
        afterPost.consume()
        afterPost.secure = true
      }
      let secureResult = await afterPost.paste()
      afterPost.destination.enter(afterPost.field)
      precondition(
        secureResult == .blocked && afterPost.keys == [9] && afterPost.board.restores == 0)
      let slow = FakeTree()
      slow.timeout = .seconds(5)
      slow.dispatched = { [unowned slow] in
        slow.board.read = true  // clipboard manager
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(25))
          precondition(slow.board.restores == 0)
          slow.consume()
        }
      }
      let delayed = await slow.paste()
      precondition(delayed == .verified && slow.board.restores == 1)
      slow.dispatched = nil
      let next = await slow.paste("!")
      precondition(next == .verified && slow.value.value == "🌊 bat! cat")
      let overlap = FakeTree()
      overlap.timeout = .seconds(5)
      overlap.dispatched = { [unowned overlap] in
        overlap.destination.pressReturn(in:overlap.field)
        precondition(overlap.keys == [9])
        Task { @MainActor in
          let refused = await overlap.paste("second")
          precondition(refused == .blocked)
          overlap.consume()
        }
      }
      let primary = await overlap.paste()
      precondition(primary == .verified && overlap.keys == [9])
      let hung = FakeTree()
      hung.dispatched = { [unowned hung] in hung.board.read = true }
      let stuck = await hung.paste()
      let second = await hung.paste("another")
      hung.destination.enter(hung.field)
      // An app that never confirms still takes the next dictation, and the clipboard comes back.
      precondition(stuck == .unverified && second == .unverified && hung.keys == [9, 9])
      try? await Task.sleep(for: .milliseconds(300))
      precondition(hung.board.restores == 2)
      // An empty web editor says "\n" and loses it when the text lands.
      let web = FakeTree()
      web.value = EditorState(value: "\n", selection: NSRange(location: 0, length: 0))
      web.dispatched = { [unowned web] in
        web.board.read = true
        web.value = EditorState(value: "Hello there.", selection: NSRange(location: 12, length: 0))
      }
      let landed = await web.paste("Hello there.")
      precondition(landed == .verified && web.board.restores == 1)
      web.destination.enter(web.field)
      precondition(web.keys == [9, 36])
      let wrong = FakeTree()
      wrong.value = EditorState(value: "\n", selection: NSRange(location: 0, length: 0))
      wrong.dispatched = { [unowned wrong] in
        wrong.board.read = true
        wrong.value = EditorState(value: "Hello there", selection: NSRange(location: 11, length: 0))
      }
      let partial = await wrong.paste("Hello there.")
      precondition(partial == .unverified)
      let external = FakeTree()
      external.dispatched = { [unowned external] in
        external.consume()
        external.board.count += 1
      }
      let interrupted = await external.paste()
      precondition(interrupted == .unverified && external.board.restores == 0)
      let denied = FakeTree()
      denied.board.denied = true
      let pasted = await denied.paste()
      precondition(pasted == .verified && denied.board.restores == 0)
      denied.value = normal.value.replacing(with: "different")!
      denied.destination.enter(denied.field)
      precondition(denied.keys == [9])
      // A terminal reads the text and cannot show it: one press is still enough to send it, once.
      let opaque = FakeTree()
      opaque.readable = false
      let unknown = await opaque.paste()
      precondition(unknown == .taken && opaque.keys == [9] && opaque.board.restores == 0)
      opaque.destination.enter(opaque.field)
      opaque.destination.enter(opaque.field)
      precondition(opaque.keys == [9, 36])
      opaque.destination.pressReturn(in: opaque.field)
      precondition(opaque.keys == [9, 36, 36])
      let moved = FakeTree()
      moved.readable = false
      let left = moved.field
      _ = await moved.paste()
      moved.loseFocus()
      moved.destination.enter(left)
      moved.destination.enter(moved.field)
      precondition(moved.keys == [9])
      let empty = FakeTree()
      let whitespace = await empty.paste("  \n")
      precondition(whitespace == .blocked && empty.keys.isEmpty)
      let accepted = FakeTree()
      let applied = await accepted.destination.replace(
        "dog", into: accepted.field, selection: "cat", range: NSRange(location: 3, length: 3))
      precondition(applied == .verified && !accepted.destination.deleteLast(in: accepted.field))
      accepted.destination.enter(accepted.field)
      precondition(accepted.keys == [9] && accepted.value.value == "🌊 dog cat")
      let rewrite = FakeTree()
      for (word, start) in [("car", 3), ("cat", 7)] {
        let result = await rewrite.destination.replace(
          "dog", into: rewrite.field,
          selection: word, range: NSRange(location: start, length: 3))
        precondition(result == .blocked && rewrite.board.count == 0)
      }
      rewrite.board.offered = { [unowned rewrite] in
        rewrite.value = EditorState(
          value: rewrite.value.value, selection: NSRange(location: 7, length: 3))
      }
      let stale = await rewrite.destination.replace(
        "dog", into: rewrite.field,
        selection: "cat", range: NSRange(location: 3, length: 3))
      precondition(stale == .blocked && rewrite.keys.isEmpty)
      let id = UUID()
      var edits = WordEdits(id, "a cat.")
      precondition(edits.update("a bat.", undo: false) == Correction(id, "cat", "bat"))
      precondition(edits.update("a cat.", undo: true) == Correction(id, "cat", "bat", undo: true))
      precondition(edits.update("a completely new sentence", undo: false) == nil)
      print("PASS Destination fixtures")
    }
  }
#endif

// Compile with -DDESTINATION_REWRITE_CONTRACT after the integrator extends v1.
// Two occurrences can have identical text. A text-only Context cannot pin the first one.
#if DESTINATION_REWRITE_CONTRACT
  import Contracts
  import Foundation

  @MainActor func rewriteContract(_ destination: any Contracts.Destination, _ field: Field) async {
    let snapshot = await destination.context(field)
    guard let range = snapshot.selectionRange else { return }
    _ = await destination.replace("dog", into: field, selection: snapshot.selection, range: range)
  }
#endif
