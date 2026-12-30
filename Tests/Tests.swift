import AppKit
import Contracts
import Core
import Foundation
import Harness
import Language
import Persistence

@main @MainActor enum Checks {
  static func main() async throws {
    setbuf(stdout, nil)
    if CommandLine.arguments.dropFirst().first == "download", let port = Int(CommandLine.arguments.last!) {
      print("RUN loopback download")
      return try await downloadTests(port: port)
    }
    if CommandLine.arguments.last == "rewrite-bench" { return await rewriteBench() }
    if CommandLine.arguments.dropFirst().first == "--crash-stage" {
      try crashChild()
      exit(99)
    }
    if CommandLine.arguments.dropFirst().first == "snapshots", let folder = CommandLine.arguments.last {
      return try Snapshots.write(to: URL(fileURLWithPath: folder))
    }
    if CommandLine.arguments.last == "clicks" {
      NSApplication.shared.setActivationPolicy(.accessory)
      Task {
        do { try await clicksOnScreen() } catch { print(error) }
        exit(0)
      }
      return NSApp.run()
    }
    if CommandLine.arguments.last == "pill" {
      _ = NSApplication.shared
      return try await pillOnScreen()
    }
    if CommandLine.arguments.last == "interface" {
      try interfaceStateTests()
      return try await feedbackTests()
    }
    if CommandLine.arguments.last == "terms" { return LanguageTests.bench(requireTerms: true) }
    if CommandLine.arguments.last == "language" { return LanguageTests.run() }
    if CommandLine.arguments.last == "language-contract" { return try LanguageContract.run() }
    if CommandLine.arguments.last != "states" {
      print("RUN contracts")
      try await contracts()
      print("RUN sessionTests")
      try await sessionTests()
      print("RUN languageSession")
      let entry = try await languageSession(speech: Voice(), store: Memory(),
        file: URL(fileURLWithPath: "/virtual/clip.pcm"), samples: 16000,
        snippets: ["plain": "Expanded text"])
      precondition(entry.text == "Expanded text" && entry.edits.first?.kind == .snippet)
      print("RUN waveTwoTests")
      try await waveTwoTests()
      print("RUN linkTests")
      await linkTests()
      print("RUN CaptureTests")
      try CaptureTests.run()
      print("RUN TriggersTests")
      try TriggersTests.run()
      print("RUN DestinationTests")
      await DestinationTests.main()
      print("RUN SpeechChecks")
      try await SpeechChecks.main()
      print("RUN interfaceStateTests")
      try interfaceStateTests()
      try await feedbackTests()
      print("RUN persistenceTests")
      try persistenceTests()
      print("PASS contracts and SQLite")
      print("RUN LanguageContract")
      try LanguageContract.run()
      print("RUN LanguageTests")
      LanguageTests.run()
    }
    print("RUN boundaries()")
    boundaries()
    print("RUN deliveryPolicy()")
    deliveryPolicy()
    print("RUN Sequences")
    Sequences.run()
  }
  static func contracts() async throws {
    let controls = Controls()
    let trigger: any Trigger = controls
    var gestures = [Gesture]()
    try trigger.start { gestures.append($0) }
    controls.fire(.press)
    trigger.stop()
    controls.fire(.release)
    precondition(gestures == [.press])
    let mic: any Recorder = Microphone()
    var level: Float = 0
    var prefix = 0
    let id = UUID()
    try mic.start(id) {
      switch $0 {
      case .level(_, let value): level = value
      case .committed(let audio): prefix = audio.samples
      default: break
      }
    }
    guard let audio = mic.finish() else { fatalError() }
    precondition(audio.id == id && prefix == audio.samples && level > 0)
    try mic.start(UUID()) { _ in }
    mic.discard()
    precondition(mic.finish() == nil)
    let voice: any Speech = Voice()
    try await voice.prepare()
    let state = await voice.state()
    let result = try await voice.transcribe(audio, words: ["custom"])
    precondition(state == .ready && result.biased == "custom")
    await voice.cancel(id)
    do {
      _ = try await voice.transcribe(audio, words: [])
      fatalError()
    } catch is CancellationError {}
    let editor = Editor()
    let field = Field(1, UUID(), "editor")
    let destination: any Destination = editor
    var changes = 0
    var observed: Correction?
    destination.observe { _ in changes += 1 }
    editor.field = field
    destination.corrections(id, in: field) { observed = $0 }
    let correction = Correction(id, "ritmi", "README")
    editor.correction?(correction)
    let verified = await destination.paste("test", into: field)
    precondition(verified == .verified)
    destination.enter(field)
    let context = await destination.context(field)
    editor.field = nil
    precondition(changes == 2 && context.nearby == "test\n" && observed == correction)
    let blocked = await destination.paste("test", into: field)
    precondition(blocked == .blocked)
    for engine: any TextEngine in [Words() as any TextEngine, Literal()] {
      let words = engine.words(
        context, vocabulary: Array(repeating: "word", count: 40), app: "editor")
      precondition(words.count <= 30)
      precondition(
        engine.interpret(
          result, context: context, words: words, app: "editor", preferences: Preferences())
          == .text("plain"))
    }
    let rewriter: any Rewriter = Echo()
    let proposal = try await rewriter.rewrite(selection: "A", instruction: "B")
    precondition(proposal == "AB")
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let entry = Entry(audio, result, "test", "editor",
      edits: [Edit(range: 0..<4, before: result.plain, kind: .snippet)])
    for store: any Store in [Memory() as any Store, try History(file)] {
      try store.save(entry)
      try store.save(entry)
      let rows = try store.history()
      precondition(rows == [entry])
      var prefs = Preferences()
      prefs.literal = true
      try store.update(prefs)
      let loaded = try store.preferences()
      precondition(loaded == prefs)
      try store.learn(correction)
      try store.learn(correction)
      let single = try store.vocabulary()
      try store.learn(Correction(UUID(), "ritmi", "README"))
      let two = try store.vocabulary()
      try store.learn(Correction(id, "ritmi", "README", undo: true))
      let undone = try store.vocabulary()
      precondition(single.isEmpty && two == ["README"] && undone.isEmpty)
    }
    let reopened = try History(file).history()
    precondition(reopened == [entry])
  }
  static func boundaries() {
    let f = Field(1, UUID(), "editor")
    let id = UUID()
    let second = UUID()
    let file = URL(fileURLWithPath: "/virtual/clip")
    var state = Coordinator()
    @discardableResult func input(_ gesture: Gesture, _ ms: Int) -> [Effect] {
      state.handle(.gesture(gesture), at: ms, field: f, nextID: id)
    }
    input(.press, 0)
    input(.release, 249)
    precondition(state.capture != nil && state.phase != .closing)
    input(.press, 300)
    input(.release, 301)
    precondition(state.phase == .closing)
    input(.cancel, 302)
    input(.press, 400)
    input(.release, 5650)
    precondition(state.capture != nil && state.phase != .closing)  // Holding is just a slow tap.
    input(.cancel, 5651)
    state = Coordinator()
    input(.press, 700)
    input(.chord, 703)
    input(.release, 704)
    precondition(state.capture == nil)
    input(.connected(2), 1000)
    precondition(input(.link(epoch: 1, ms: 1000), 1001).isEmpty)
    precondition(input(.link(epoch: 2, ms: 0), 1001).isEmpty)
    precondition(input(.link(epoch: 2, ms: 1001), 1001).count == 1)
    precondition(input(.link(epoch: 2, ms: 1400), 1400).isEmpty)
    precondition(input(.link(epoch: 2, ms: 1401), 1401).count == 1)
    input(.orange(epoch: 2, ms: 2000), 2000)
    input(.orange(epoch: 2, ms: 2299), 2299)
    precondition(state.capture == nil)
    input(.orange(epoch: 2, ms: 3000), 3000)
    input(.orange(epoch: 2, ms: 3300), 3300)
    precondition(state.phase == .closing)
    _ = state.handle(.closed(id, Audio(id, file, 8000)), at: 3310, field: f)
    input(.link(epoch: 2, ms: 3560), 3560)
    precondition(state.queue.last?.send == true)
    _ = state.handle(.gesture(.toggle), at: 3570, field: f, nextID: second)
    _ = state.handle(.interrupted(second), at: 3600, field: f)
    _ = state.handle(.closed(second, Audio(second, file, 100)), at: 3601, field: f)
    input(.send, 3602)
    precondition(state.queue.last?.send == false)
    precondition(state.handle(.recognized(second, "second"), at: 3700, field: f).isEmpty)
    guard
      case .deliver(id, _, _)? = state.handle(.recognized(id, "first"), at: 3800, field: f).first
    else { fatalError() }
    guard
      case .deliver(second, _, _)? = state.handle(.pasted(id, .verified), at: 3801, field: f).last
    else { fatalError() }
    precondition(state.handle(.pasted(second, .verified), at: 3802, field: f).isEmpty)
    input(.toggle, 4000)
    _ = state.handle(.sleep, at: 4001, field: nil)
    precondition(state.phase == .closing)
    _ = state.handle(.closed(id, Audio(id, file, 10)), at: 4002, field: f)
    guard case .savedOnly(id)? = state.handle(.recognized(id, "safe"), at: 4010, field: f).first
    else { fatalError() }
    print("PASS gesture boundaries and ordered callbacks")
  }

  static func deliveryPolicy() {
    let field = Field(42, UUID(), "trusted")
    let other = Field(42, UUID(), "trusted")
    let file = URL(fileURLWithPath: "/virtual/clip")
    for verified in [true, false] {
      for enabled in [true, false] {
        enum Request { case shortcut, linkDuringPaste, none }
        for request in [Request.shortcut, .linkDuringPaste, .none] {
          var preferences = Preferences()
          if !enabled { preferences.askFirst.insert(field.bundleID) }
          var state = Coordinator(preferences)
          let id = UUID()
          @discardableResult func issue(_ event: Event, target: Field? = nil) -> [Effect] {
            state.handle(event, at: 0, field: target ?? field, nextID: id)
          }
          issue(.gesture(.toggle))
          issue(.gesture(request == .shortcut ? .send : .toggle))
          issue(.closed(id, Audio(id, file, 1)))
          guard case .deliver(id, field, "hello")? = issue(.recognized(id, "hello")).first else {
            fatalError()
          }
          precondition(issue(.recognized(id, "duplicate")).isEmpty)
          if request == .linkDuringPaste {
            issue(.gesture(.connected(1)))
            precondition(issue(.gesture(.link(epoch: 1, ms: 0))).isEmpty)
          }
          let response = issue(.pasted(id, verified ? .verified : .unverified))
          if request == .none {
            precondition(response.isEmpty)
          } else if verified && enabled {
            guard case .enter(id, field)? = response.first else { fatalError() }
          } else {
            guard case .confirm(id)? = response.first else { fatalError() }
            precondition(issue(.gesture(.send), target: other).isEmpty)
          }
          precondition(issue(.pasted(id, .verified)).isEmpty)
        }
      }
    }
    for event: Event in [.lostFocus, .sleep, .gesture(.cancel)] {
      var state = Coordinator()
      let id = UUID()
      _ = state.handle(.gesture(.toggle), at: 0, field: field, nextID: id)
      _ = state.handle(.gesture(.send), at: 500, field: field)
      _ = state.handle(.closed(id, Audio(id, file, 1)), at: 501, field: field)
      _ = state.handle(event, at: 502, field: other)
      let effects = state.handle(.recognized(id, "hello"), at: 503, field: field)
      if case .gesture(.cancel) = event {
        precondition(effects.isEmpty)
      } else {
        guard case .savedOnly(id)? = effects.first else { fatalError() }
      }
      precondition(state.handle(.pasted(id, .verified), at: 504, field: field).isEmpty)
    }
    // Both buttons of the microphone together cancel, whichever comes first. Apart, they do not.
    for (first, second, gap, cancels) in [("o", "l", 120, true), ("l", "o", 120, true), ("o", "l", 400, false)] {
      var state = Coordinator()
      let id = UUID()
      func press(_ key: String, _ ms: Int) -> [Effect] {
        state.handle(.gesture(key == "o" ? .orange(epoch: 1, ms: ms) : .link(epoch: 1, ms: ms)), at: ms, field: field, nextID: id)
      }
      _ = state.handle(.gesture(.connected(1)), at: 0, field: field)
      _ = press("o", 1000)
      _ = press(first, 5000)
      _ = state.handle(.closed(id, Audio(id, file, 1)), at: 5001, field: field)
      let early = state.handle(.recognized(id, "hello"), at: 5050, field: field)
      guard case .wait(200)? = early.first else { fatalError("\(early)") }
      if gap > 250 {
        guard case .deliver? = state.handle(.tick, at: 5250, field: field).first else { fatalError() }
      }
      let effects = press(second, 5000 + gap)
      if cancels {
        guard case .cancel(id)? = effects.first, state.queue.isEmpty, state.capture == nil else { fatalError() }
      } else {
        precondition(effects.isEmpty && state.queue.first?.send == true)
      }
    }
    // The text goes where the cursor is when the user stops. After that, moving away blocks it.
    for late in [false, true] {
      var state = Coordinator()
      let id = UUID()
      _ = state.handle(.gesture(.toggle), at: 0, field: field, nextID: id)
      _ = state.handle(.lostFocus, at: 100, field: nil)
      _ = state.handle(.gesture(.toggle), at: 500, field: other)
      _ = state.handle(.closed(id, Audio(id, file, 1)), at: 501, field: other)
      if late { _ = state.handle(.lostFocus, at: 502, field: nil) }
      let effect = state.handle(.recognized(id, "hello"), at: 503, field: other).first
      if late {
        guard case .savedOnly(id)? = effect else { fatalError() }
      } else {
        guard case .deliver(id, other, "hello")? = effect else { fatalError() }
      }
    }
    print("PASS per-app send, confirmation, focus loss and cancellation")
  }
}
