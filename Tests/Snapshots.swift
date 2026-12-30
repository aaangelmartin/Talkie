import AppKit
import Contracts
import Foundation
import Harness
import SwiftUI
@testable import Interface

/// Draws every screen off screen at 2x with the sample content of the design previews.
/// `Checks snapshots <folder>`. Keep the images out of the repository.
@MainActor enum Snapshots {
  static let now = Date(timeIntervalSince1970: 1_800_000_000)
  /// The still bars of the design previews.
  static let bars: [Float] = [
    0.2, 0.35, 0.6, 0.9, 0.7, 1, 0.8, 0.55, 0.85, 0.65, 0.95, 0.75, 0.5, 0.7, 0.4, 0.6, 0.3, 0.2,
  ]
  static let apps = ["claude": "Claude", "slack": "Slack", "terminal": "Terminal", "notes": "Notes"]

  static func entry(
    _ text: String, _ app: String, minutes: Double, seconds: Int = 6, outcome: Entry.Outcome = .pasted,
    original: String? = nil, edits: [Edit] = []
  ) -> Entry {
    Entry(
      Audio(UUID(), URL(fileURLWithPath: "/virtual/clip.pcm"), seconds * API.sampleRate), Transcript(original ?? text),
      text, app, date: now.addingTimeInterval(-minutes * 60), edits: edits, outcome: outcome)
  }
  static func workspace(_ spanish: Bool = false) -> Workspace {
    let w = Preview.ready.make()
    w.apps = apps
    w.preferences.interfaceLanguage = spanish ? .spanish : .english
    w.devices.microphones = [Device("mac", name: spanish ? "Micrófono del MacBook Pro" : "MacBook Pro Microphone", state: .selected)]
    w.devices.grants = [.microphone: .allowed, .accessibility: .allowed]
    return w
  }
  static func recording(_ w: Workspace, seconds: Double) {
    w.capture = .recording
    w.started = Date().addingTimeInterval(-seconds - 0.3)
    w.levels = bars
  }
  static func samples(_ spanish: Bool) -> [Entry] {
    let merge = spanish ? "Haz merge de la rama principal y luego rebase." : "Merge the main branch and then rebase."
    let meet = spanish ? "Quedamos el jueves a las cinco." : "Let’s meet on Thursday at five."
    let explain = spanish ? "¿Me lo explicas otra vez, más fácil?" : "Can you explain this again, but simpler?"
    return [
      entry(merge, "claude", minutes: 2), entry(meet, "slack", minutes: 14),
      entry(explain, "claude", minutes: 61, outcome: .switched),
    ]
  }
  static func refactor(_ spanish: Bool) -> Entry {
    let head = spanish ? "Refactoriza la función " : "Refactor the "
    let tail = spanish ? "." : " function."
    let start = head.count
    return entry(
      head + "getUserById" + tail, "terminal", minutes: 20, original: head + "get user by ID" + tail,
      edits: [Edit(range: start..<start + 11, before: "get user by ID", kind: .symbol)])
  }

  static func write(to folder: URL) throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let staging = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let files = FileManager.default
    try files.createDirectory(at: staging, withIntermediateDirectories: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: staging) }
    for path in [
      "design/fonts/RedHatDisplay-ExtraBold.woff2", "design/fonts/OFL.txt", "design/assets/Brand/walkie.png", "design/assets/Brand/walkie-side.png", "NOTICE",
    ] {
      let source = root.appendingPathComponent(path)
      try files.copyItem(at: source, to: staging.appendingPathComponent(source.lastPathComponent))
    }
    let icon = root.appendingPathComponent(".build/Talkie.app/Contents/Resources/Talkie.icns")
    if files.fileExists(atPath: icon.path) { try files.copyItem(at: icon, to: staging.appendingPathComponent("Talkie.icns")) }
    Brand.resources = staging
    _ = NSApplication.shared
    for spanish in [false, true] {
      let strings = Localization(spanish ? .spanish : .english, root: root.appendingPathComponent("Interface"))
      func save(_ name: String, margin: CGFloat = 48, comfort: Comfort = Comfort(), _ view: some View) throws {
        guard let data = Gallery.draw(view, comfort: comfort, margin: margin)?.representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: folder.appendingPathComponent(name + (spanish ? "-es.png" : "-en.png")))
      }
      func floating(_ view: some View, _ finish: Finish, _ radius: CGFloat) -> some View {
        view.skin(finish.halo, Corner(radius), floats: true)
      }
      func window(_ view: some View) -> some View { floating(view, .body, Radius.window) }

      // The pill, in every state.
      var pills: [(String, Workspace)] = []
      func pill(_ name: String, _ change: (Workspace) -> Void) {
        let w = workspace(spanish)
        change(w)
        pills.append((name, w))
      }
      pill("holding") { recording($0, seconds: 7) }
      pill("resting") { $0.preferences.alwaysPill = true }
      pill("dji") { recording($0, seconds: 12); $0.devices.link = .connected(epoch: 1) }
      pill("preparing") { $0.queued = 1; $0.delivery = .transcribing; $0.devices.model = .preparing }
      pill("transcribing") { $0.queued = 1; $0.delivery = .transcribing }
      for notice in Notice.allCases { pill(notice.rawValue) { $0.notice = notice } }
      for (name, w) in pills {
        guard let state = PillState(w) else { fatalError("No pill for \(name)") }
        try save("pill-" + name, floating(PillView(state: state, workspace: w, strings: strings), .pillBody, Radius.pill))
      }
      let hands = workspace(spanish)
      recording(hands, seconds: 7)
      try save("pill-contrast", comfort: Comfort(contrast: true, opaque: true, still: true),
        floating(PillView(state: PillState(hands)!, workspace: hands, strings: strings), .pillBody, Radius.pill))
      let text = spanish
        ? "Hola, Marta: ¿puedes revisar el documento antes del jueves? Gracias."
        : "Hi Marta, could you review the document before Thursday? Thanks."
      for copyOnly in [false, true] {
        let w = workspace(spanish)
        try save("rewrite" + (copyOnly ? "-copy" : ""), floating(
          ProposalView(proposal: Proposal("", text, copyOnly: copyOnly), workspace: w, strings: strings), .pillBody, Radius.pill))
      }

      // Menu bar icon.
      try save("icons", margin: 0, HStack(spacing: 28) {
        ForEach(StatusIcon.allCases, id: \.self) { icon in
          HStack(spacing: 8) {
            Image(nsImage: icon.image(ink: .ink)).frame(width: 20, height: 22)
            Text(strings.text(icon.key)).type(.body)
          }
        }
      }.padding(.horizontal, 18).padding(.vertical, 9).background { Corner(10).fill(Finish.section.tint) })

      try save("icons-large", margin: 0, HStack(spacing: 44) {
        ForEach(StatusIcon.allCases, id: \.self) { icon in
          VStack(spacing: 18) {
            Image(nsImage: icon.image(ink: .ink)).resizable().frame(width: 120, height: 132)
            Image(nsImage: icon.image(ink: .ink)).frame(width: 20, height: 22)
            Text(strings.text(icon.key)).type(.body)
          }
        }
      }.padding(36).background { Corner(10).fill(Finish.section.tint) })

      // Menu.
      func menu(_ name: String, _ change: (Workspace) -> Void) throws {
        let w = workspace(spanish)
        w.history = samples(spanish)
        change(w)
        try save("menu" + name, window(MenuView(workspace: w, strings: strings, routes: Routes(), now: now)))
      }
      try menu("") { _ in }
      try menu("-recording") { recording($0, seconds: 7) }
      try menu("-model") { $0.devices.model = .downloading(received: 172_000_000, total: 632_314_500) }
      try menu("-permission") { $0.devices.grants[.accessibility] = .unasked; $0.history = [] }
      try menu("-recovered") {
        $0.recovered = [Audio(UUID(), URL(fileURLWithPath: "/virtual/clip.pcm"), 12 * API.sampleRate, incomplete: true)]
      }

      // Settings.
      let full = workspace(spanish)
      full.levels = bars
      full.testing = true
      full.history = (0..<34).map { _ in entry("Supabase", "claude", minutes: 90) }
      full.terms = [
        Term("Supabase", source: .manual), Term("README", source: .manual, spoken: ["ridmi"]), Term("linter", source: .learned),
      ]
      full.learned = ["linter": now.addingTimeInterval(-86400)]
      full.preferences.snippets = spanish
        ? ["mi correo": "hola@ejemplo.com", "firma": "Un saludo,\nMarta"] : ["my email": "hello@example.com", "sign off": "Best,\nMarta"]
      full.preferences.styles = ["claude": "standard", "terminal": "terminal", "slack": "casual"]
      full.preferences.askFirst = ["claude"]
      full.preferences.excluded = ["notes"]
      full.preferences.dji = true
      full.devices.link = .connected(epoch: 1)
      full.devices.grants[.bluetooth] = .allowed
      for section in Section.allCases {
        let place = Place()
        place.section = section
        if section == .talk {
          full.devices.link = .disabled
          full.preferences.dji = false
        }
        try save("settings-" + section.rawValue, window(
          SettingsView(workspace: full, strings: strings, routes: Routes(), place: place, now: now)
            .frame(width: 700, height: section == .apps ? 620 : 476)))
        full.devices.link = .connected(epoch: 1)
        full.preferences.dji = true
      }

      // Lists, drawn in the frame of the design previews.
      let log = workspace(spanish)
      log.history = [samples(spanish)[0], refactor(spanish), samples(spanish)[2]]
      try save("history-window", window(
        HistoryView(workspace: log, strings: strings, now: now).frame(width: 560, height: 420)))
      try save("history-rows", Listing {
        ForEach(log.history, id: \.audio.id) { HistoryRow(entry: $0, workspace: log, strings: strings, now: now) }
      }.frame(width: 550).background { Skin(finish: .plate, shape: Corner(Radius.glass)) })
      try save("history-open", Listing {
        HistoryRow(entry: refactor(spanish), workspace: log, strings: strings, now: now, open: true)
      }.frame(width: 550).background { Skin(finish: .plate, shape: Corner(Radius.glass)) })
      let asks = workspace(spanish)
      asks.devices.grants = [.microphone: .allowed]
      try save("permissions", Listing {
        PermissionRow(permission: .microphone, workspace: asks, strings: strings)
        PermissionRow(permission: .accessibility, workspace: asks, strings: strings, main: true)
        PermissionRow(permission: .bluetooth, workspace: asks, strings: strings)
      }.frame(width: 550).background { Skin(finish: .plate, shape: Corner(Radius.glass)) })

      // Guide.
      for step in 1...6 {
        let w = workspace(spanish)
        if step == 2 {
          w.devices.grants[.accessibility] = .unasked
          w.devices.model = .downloading(received: 172_000_000, total: 632_314_500)
        }
        if step == 3 {
          w.testing = true
          w.preferences.dji = true
          w.devices.link = .busy
        }
        if step == 5 {
          w.tried = [.talk]
          w.devices.link = .connected(epoch: 1)
        }
        if step == 4 || step == 5 {
          recording(w, seconds: 3)
          w.held = true
        }
        try save("guide-\(step)", window(GuideView(w, strings, step: step) {}.frame(height: 577)))
      }
      // The lesson at every moment, with each device.
      for (name, mic, tried, talking) in [
        ("mic-1", true, [], false), ("mic-2", true, [Lesson.talk], false), ("mic-3", true, [.talk, .send], true),
        ("key-1", false, [], false), ("key-2", false, [.talk], true), ("key-3", false, Lesson.allCases, false),
      ] as [(String, Bool, [Lesson], Bool)] {
        let w = workspace(spanish)
        if mic { w.devices.link = .connected(epoch: 1) }
        if talking { recording(w, seconds: 3) }
        w.tried = Set(tried)
        try save("lesson-" + name, window(LessonView(workspace: w, strings: strings, microphone: .constant(mic)).padding(14).frame(width: 520)))
      }
      try save("about", window(AboutView(strings).frame(width: 520, height: 480)))

      // Controls.
      try save("controls", VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 16) {
          Switch(label: "", on: true) { _ in }
          Switch(label: "", on: false) { _ in }
          Segments(label: "", options: [(0, "English"), (1, "Español")], selection: 0) { _ in }
        }
        HStack(spacing: 16) {
          Select(label: "", options: [(0, "MacBook Pro Microphone")], selection: 0) { _ in }
          Field(label: "", text: .constant("Supabase"))
        }
        HStack(spacing: 16) {
          Button(strings.text("guide.done")) {}.buttonStyle(.main)
          Button(strings.text("test.microphone")) {}.buttonStyle(.rubber)
          Button(strings.text("cancel")) {}.buttonStyle(.quiet)
          Button(strings.text("history.clear")) {}.buttonStyle(.danger)
          Button(strings.text("test")) {}.buttonStyle(.rubber).disabled(true)
        }
        HStack(spacing: 16) {
          KeyCap(text: strings.text("key.name"))
          KeyCap(text: strings.text("key.name"), down: true)
          ForEach([Lamp.rec, .ready, .link, .off], id: \.self) { Light(lamp: $0) }
        }
      }.padding(16).frame(width: 550, alignment: .leading).background { Skin(finish: .plate, shape: Corner(Radius.glass)) })
    }
    print("Snapshots in", folder.path)
  }
}
private extension Finish {
  var tint: Color {
    if case .solid(let tint)? = paints.first { return tint.color }
    return .clear
  }
}

/// `Checks pill`: puts the real pill on screen for three seconds and checks that its window
/// follows the text. Only for a Mac with someone in front of it.
@MainActor func pillOnScreen() async throws {
  let w = Workspace()
  w.devices.grants = [.microphone: .allowed, .accessibility: .allowed]
  w.devices.model = .ready
  let pill = PillController(w, Localization())
  func frames() -> [CGRect] {
    (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap {
      guard $0[kCGWindowOwnerPID as String] as? pid_t == getpid(),
        let bounds = $0[kCGWindowBounds as String] as? NSDictionary else { return nil }
      return CGRect(dictionaryRepresentation: bounds)
    }.sorted { $0.width < $1.width }
  }
  func step(_ name: String, _ change: () -> Void) async throws {
    change()
    try await Task.sleep(for: .milliseconds(600))
    guard let state = PillState(w), let frame = frames().first else { fatalError("No pill for \(name)") }
    let wanted = NSHostingView(rootView: PillView(state: state, workspace: w, strings: Localization())).fittingSize
    print(name, frame, "wanted", wanted)
    precondition(abs(frame.width - wanted.width) <= 1 && abs(frame.height - wanted.height) <= 1)
  }
  w.started = Date()
  try await step("holding") { w.capture = .recording }
  try await step("transcribing") {
    w.capture = .idle
    w.queued = 1
  }
  try await step("pasted") {
    w.queued = 0
    w.notice = .pasted
  }
  // A press on the talk key and on a window arrive while another app is in front.
  func press(_ window: NSWindow, _ point: NSPoint) async throws {
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      window.sendEvent(NSEvent.mouseEvent(
        with: kind, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
      try await Task.sleep(for: .milliseconds(80))
    }
    try await Task.sleep(for: .milliseconds(50))
  }
  var talks = 0
  w.perform = { if case .talk = $0 { talks += 1 } }
  w.notice = nil
  try await step("clicked") { w.capture = .recording }
  let panel = NSApp.windows.filter { $0.isVisible && !$0.ignoresMouseEvents }.min { $0.frame.width < $1.frame.width }!
  try await press(panel, NSPoint(x: panel.frame.width - 17, y: 23))
  precondition(talks == 1, "The talk key ignored a click")
  let windows = Windows(Localization())
  var done = false
  windows.show(.guide, title: "Talkie", size: NSSize(width: 520, height: 577), GuideView(w, Localization(), step: 6) { done = true })
  try await Task.sleep(for: .milliseconds(500))
  let guide = NSApp.windows.first { $0.title == "Talkie" && $0.isVisible && $0.styleMask.contains(.titled) }!
  NSApp.deactivate()
  try await press(guide, NSPoint(x: 440, y: 30))
  precondition(done, "The guide ignored a click")
  windows.close(.guide)
  withExtendedLifetime(pill) { print("PASS pill window follows its text, and clicks arrive") }
}

/// `Checks clicks`: real clicks over the guide and the pill, with an opaque window behind that
/// catches whatever goes through. It borrows the pointer for a moment.
@MainActor func clicksOnScreen() async throws {
  let w = Workspace()
  w.devices.grants = [.microphone: .allowed, .accessibility: .allowed]
  w.devices.model = .ready
  let area = NSScreen.main!.visibleFrame
  let net = NSWindow(contentRect: area.insetBy(dx: 40, dy: 10), styleMask: [.borderless], backing: .buffered, defer: false)
  net.isReleasedWhenClosed = false
  net.backgroundColor = .darkGray
  net.level = .floating
  net.orderFrontRegardless()
  var hits = [ObjectIdentifier: Int]()
  let monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
    if let window = event.window { hits[ObjectIdentifier(window), default: 0] += 1 }
    return nil
  }
  let windows = Windows(Localization())
  windows.show(.guide, title: "Talkie", size: NSSize(width: 520, height: 577), GuideView(w, Localization()) {})
  let guide = NSApp.windows.first { $0.styleMask.contains(.titled) && $0.isVisible }!
  guide.level = .floating
  guide.orderFrontRegardless()
  let pill = PillController(w, Localization())
  w.started = Date()
  w.capture = .recording
  try await Task.sleep(for: .milliseconds(700))
  let panel = NSApp.windows.filter { $0.isVisible && !$0.ignoresMouseEvents && $0 is NSPanel }.first!
  var missed = 0
  let pointer = CGEvent(source: nil)!.location, top = NSScreen.screens[0].frame.maxY
  for window in [guide, panel] {
    hits = [:]
    let f = window.frame
    var sent = 0
    for x in [0.06, 0.25, 0.4, 0.62, 0.94] {
      for y in [0.03, 0.1, 0.5, 0.9, 0.97] {
        let point = CGPoint(x: f.minX + f.width * x, y: top - (f.minY + f.height * y))
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
          CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        }
        sent += 1
        for _ in 0..<20 where hits.values.reduce(0, +) < sent { try await Task.sleep(for: .milliseconds(10)) }
        if hits.values.reduce(0, +) < sent {
          print("nobody got", x, y)
          sent -= 1
        }
      }
    }
    try await Task.sleep(for: .milliseconds(150))
    let got = hits[ObjectIdentifier(window)] ?? 0
    print(window === guide ? "guide" : "pill", "received", got, "of", sent, "through", hits[ObjectIdentifier(net)] ?? 0)
    missed += sent - got
  }
  CGWarpMouseCursorPosition(pointer)
  monitor.map(NSEvent.removeMonitor)
  withExtendedLifetime(pill) { net.close() }
  precondition(missed == 0, "Clicks went through")
  print("PASS clicks land on the guide and the pill")
}
