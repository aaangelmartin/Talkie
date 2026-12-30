import AppKit
import Contracts
import ImageIO
import SwiftUI

/// The walkie render, decoded at the size it is drawn. It lives as long as the guide.
enum Walkie {
  @MainActor static func load() -> CGImage? {
    let url = Brand.resources.appendingPathComponent("walkie.png")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 472,
      kCGImageSourceShouldCacheImmediately: true,
    ] as CFDictionary)
  }
}

/// Six steps to the first dictation: what it is, permissions, the microphone, try it, the keys, done.
struct GuideView: View {
  let workspace: Workspace
  let strings: Localization
  let finish: () -> Void
  @State var step: Int
  @State private var walkie: CGImage?
  @State private var heard = false
  init(_ workspace: Workspace, _ strings: Localization, step: Int = 1, finish: @escaping () -> Void) {
    self.workspace = workspace
    self.strings = strings
    self.finish = finish
    _step = State(initialValue: step)
    _walkie = State(initialValue: Walkie.load())
  }
  var body: some View {
    Shell {
      EmptyView()
    } title: {
      Text(verbatim: "Talkie").tracking(0.1)
    } trailing: {
      Text(verbatim: "\(step) / 6").type(Style.caption.sized(11, line: 14, weight: 600)).soft()
        .accessibilityLabel(strings.text("guide.step", String(step)))
    } content: {
      VStack(alignment: .leading, spacing: 18) {
        hero
        VStack(alignment: .leading, spacing: 6) {
          Text(strings.text("guide.title.\(step)")).type(.headline).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          Text(strings.text("guide.text.\(step)")).type(.body).soft().fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        switch step {
        case 1: language
        case 2: permissions
        case 3: hearing
        case 4: practice
        case 5: lessons
        default: shortcut
        }
        Spacer(minLength: 0)
        footer
      }
      .padding(14).frame(maxHeight: .infinity)
    }
    .frame(width: 520)
    .onChange(of: step, initial: true) {
      workspace.perform(.practice(step == 4 || step == 5))
      (heard, workspace.tried) = (false, [])
      // Leaving the step closes the microphone. Only the button opens it.
      if workspace.testing { workspace.perform(.test(false)) }
    }
    .onChange(of: workspace.level) { if workspace.testing, workspace.level > 0.25 { heard = true } }
  }
  /// The picture gives way: whatever the text needs, the buttons stay inside the window.
  private var hero: some View {
    GeometryReader { space in
      ZStack(alignment: .bottom) {
        Color.clear
        if step == 1 {
          Text(verbatim: "Talkie").type(.wordmark).foregroundStyle(Tint.glass.color)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(.leading, 24).padding(.bottom, 20)
        }
        if let walkie {
          Image(decorative: walkie, scale: 2).resizable().interpolation(.high).scaledToFit()
            .frame(height: space.size.height * 1.13)
            .shadow(color: Tint.walkieShadow.color, radius: 11, x: 14, y: 18)
            .padding(.bottom, -space.size.height * 0.25)
            .offset(x: step == 1 ? 90 : 0)
        }
      }
    }
    .frame(minHeight: 90, maxHeight: 210)
    .clipShape(Corner(Radius.inset))
    .skin(.hero, Corner(Radius.inset))
    .accessibilityHidden(true)
  }
  private var language: some View {
    Listing(radius: Radius.inset) {
      Row(strings.text("language")) {
        Segments(
          label: strings.text("language"),
          options: [(InterfaceLanguage.english, "English"), (.spanish, "Español")],
          selection: strings.code == "es" ? .spanish : .english
        ) { workspace.perform(.language($0)) }
      }
    }
  }
  private var permissions: some View {
    Listing(radius: Radius.inset) {
      PermissionRow(permission: .microphone, workspace: workspace, strings: strings)
      PermissionRow(permission: .accessibility, workspace: workspace, strings: strings)
      ModelRow(workspace: workspace, strings: strings)
    }
  }
  @ViewBuilder private var practice: some View {
    HStack(spacing: 16) {
      KeyCap(text: strings.text("key.name"), down: workspace.held, large: true)
      if let state = PillState(workspace), !state.resting {
        PillView(state: state, workspace: workspace, strings: strings)
          .skin(Finish.pillBody.halo, Corner(Radius.pill), floats: true)
      }
    }
    .padding(.horizontal, 10).frame(minHeight: 66)
    if workspace.missing.isEmpty {
      Text(workspace.practice ?? strings.text("guide.placeholder")).type(.body)
        .foregroundStyle(workspace.practice == nil ? Tint.inkSoft.color : Tint.ink.color)
        .fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        .skin(.screen, Corner(Radius.inset))
        .accessibilityAddTraits(.updatesFrequently)
    } else {
      Listing(radius: Radius.inset) {
        // One thing at a time, so the window keeps its size.
        switch workspace.missing.first {
        case .microphone: PermissionRow(permission: .microphone, workspace: workspace, strings: strings)
        case .accessibility: PermissionRow(permission: .accessibility, workspace: workspace, strings: strings)
        case .model, nil: ModelRow(workspace: workspace, strings: strings)
        }
      }
    }
  }
  /// Which microphone it is and whether it hears anything, before any key.
  @ViewBuilder private var hearing: some View {
    HStack(spacing: 14) {
      Circle().fill((workspace.testing ? Tint.rec : .glassOff).color).frame(width: 8, height: 8)
      Meter(levels: workspace.levels, width: 150, height: 38)
      if heard { Icon("checkmark") }
      Text(strings.text(heard ? "guide.heard" : workspace.testing ? "guide.speak" : "guide.closed")).type(.glassText)
      Spacer(minLength: 0)
      Button(strings.text(workspace.testing ? "stop" : "test")) {
        if !workspace.testing { heard = false }
        workspace.perform(.test(!workspace.testing))
      }
      .buttonStyle(.rubber).disabled(workspace.devices.grants[.microphone] != .allowed)
      .accessibilityLabel(strings.text(workspace.testing ? "test.stop" : "test.microphone"))
    }
    .padding(.horizontal, 18).padding(.vertical, 14)
    .skin(.screen, Corner(Radius.inset))
    Listing(radius: Radius.inset) {
      if workspace.devices.grants[.microphone] == .allowed {
        Row(
          title: Text(workspace.microphoneName ?? strings.text("noMicrophone")),
          detail: strings.text(workspace.microphoneName == nil ? "guide.noMicrophone" : "guide.detected"),
          strong: true, lead: { Icon("mic").offset(y: -2) }
        ) {
          Select(
            label: strings.text("microphone"),
            options: [(nil, strings.text("automatic"))] + workspace.devices.microphones.map { (Optional($0.id), $0.name) },
            selection: .some(workspace.preferences.microphone), placeholder: strings.text("noMicrophone")
          ) {
            workspace.perform(.microphone($0))
            heard = false
            if workspace.testing { for on in [false, true] { workspace.perform(.test(on)) } }
          }
        }
      } else {
        PermissionRow(permission: .microphone, workspace: workspace, strings: strings)
      }
      accessory
    }
  }
  /// Every key does its real job here, and each row gets its tick when the user makes the move.
  @ViewBuilder private var lessons: some View {
    Listing(radius: Radius.inset) {
      ForEach(Lesson.allCases, id: \.self) { lesson in
        Row(
          title: Text(strings.text("lesson." + lesson.rawValue)),
          detail: strings.text("lesson." + lesson.rawValue + ".detail"), strong: true,
          lead: {
            Icon(workspace.tried.contains(lesson) ? "checkmark.circle.fill" : "circle")
              .foregroundStyle((workspace.tried.contains(lesson) ? Tint.ready : .inkSoft).color).offset(y: -2)
          }
        ) {
          HStack(spacing: 8) {
            if linked, lesson != .cancel { MicKey(orange: lesson == .talk) }
            switch lesson {
            case .talk: KeyCap(text: strings.text("key.name"), down: workspace.held)
            case .send:
              KeyCap(text: strings.text("key.name"), down: workspace.held)
              KeyCap(text: "↩", down: false)
            case .cancel: KeyCap(text: "esc", down: false)
            }
          }
        }
        .accessibilityValue(workspace.tried.contains(lesson) ? strings.text("lesson.done") : "")
      }
    }
    Group {
      if let state = PillState(workspace), !state.resting {
        PillView(state: state, workspace: workspace, strings: strings)
          .skin(Finish.pillBody.halo, Corner(Radius.pill), floats: true)
      } else {
        Color.clear
      }
    }
    .frame(height: 66).frame(maxWidth: .infinity)
    // Asking to press again belongs to real apps. Here the move is already learnt.
    .onChange(of: workspace.notice) { if workspace.notice == .confirm { workspace.perform(.dismissNotice) } }
  }
  private var shortcut: some View {
    Listing(radius: Radius.inset) {
      Row(strings.text("key"), detail: strings.text("key.detail")) {
        KeyCap(text: strings.text("key.name"), down: workspace.held)
      }
    }
  }
  private var accessory: some View {
      Row(
        title: Text(strings.text("dji")),
        detail: strings.text(workspace.devices.link == .busy && workspace.preferences.dji ? "dji.busy" : "dji.detail"),
        strong: true,
        lead: { BluetoothIcon().offset(y: -2) }
      ) {
        if workspace.preferences.dji {
          HStack(spacing: 8) {
            if case .connected = workspace.devices.link { Light(lamp: .link) }
            Text(strings.text(linked ? "dji.connected" : workspace.devices.link == .busy ? "dji.taken" : "dji.searching"))
              .type(.body).soft()
          }
        } else {
          Button(strings.text("dji.setup")) { workspace.perform(.dji(true)) }.buttonStyle(.rubber)
        }
      }
  }
  private var linked: Bool { if case .connected = workspace.devices.link { true } else { false } }
  private var footer: some View {
    HStack(spacing: 8) {
      Spacer()
      switch step {
      case 4 where workspace.practice == nil:
        Button(strings.text("skip")) { step = 5 }.buttonStyle(.quiet)
      case 5 where workspace.tried.count < Lesson.allCases.count:
        Button(strings.text("skip")) { step = 6 }.buttonStyle(.quiet)
      case 6: Button(strings.text("guide.done"), action: finish).buttonStyle(.main).keyboardShortcut(.defaultAction)
      default: Button(strings.text("continue")) { step += 1 }.buttonStyle(.main).keyboardShortcut(.defaultAction)
      }
    }
  }
}

/// The voice model and its real progress. The download goes on while the guide does.
struct ModelRow: View {
  let workspace: Workspace
  let strings: Localization
  var body: some View {
    let model = ModelState(workspace.devices.model, strings)
    VStack(spacing: 0) {
      Row(title: Text(strings.text("model")), detail: model.detail, strong: true, lead: { Icon("waveform").offset(y: -2) }) {
        if model.ready {
          HStack(spacing: 4) { Icon("checkmark"); Text(strings.text("model.done")).type(.body) }
        } else if model.enabled {
          Button(strings.text(model.pauses ? "model.pause" : "model.get")) {
            workspace.perform(model.pauses ? .pause : .download)
          }
          .buttonStyle(.rubber)
        }
      }
      if let fraction = model.fraction {
        Progress(fraction: fraction, label: strings.text("model")).padding([.horizontal, .bottom], 14)
      }
    }
  }
}
