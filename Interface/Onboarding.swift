import AppKit
import Contracts
import ImageIO
import SwiftUI

/// Six steps to the first dictation: what it is, permissions, the microphone, try it, the keys, done.
struct GuideView: View {
  let workspace: Workspace
  let strings: Localization
  let finish: () -> Void
  @State var step: Int
  @State private var heard = false
  @State private var byMicrophone: Bool
  @Environment(\.comfort) private var comfort
  init(_ workspace: Workspace, _ strings: Localization, step: Int = 1, finish: @escaping () -> Void) {
    self.workspace = workspace
    self.strings = strings
    self.finish = finish
    _step = State(initialValue: step)
    _byMicrophone = State(initialValue: Lessons.linked(workspace))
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
        Stage(step: step, workspace: workspace, strings: strings, microphone: $byMicrophone)
        VStack(alignment: .leading, spacing: 18) {
          Text(strings.text(step == 5 ? Lessons(workspace, microphone: byMicrophone).detail : "guide.text.\(step)"))
            .type(.body).soft().fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10)
          switch step {
          case 1: language
          case 2: permissions
          case 3: hearing
          case 4: practice
          case 5: LessonSteps(workspace: workspace, strings: strings, microphone: byMicrophone)
          default: EmptyView()
          }
        }
        .id(step).transition(.turn())
        footer.id(step == 4 || step == 5 || step == 6 ? step : 0).transition(.turn())
      }
      .padding(14).frame(maxHeight: .infinity)
    }
    .frame(width: 520)
    .onChange(of: step, initial: true) {
      workspace.perform(.practice(step == 4 || step == 5))
      (heard, workspace.tried) = (false, [])
      if step != 5 { byMicrophone = linked }
      // Leaving the step closes the microphone. Only the button opens it.
      if workspace.testing { workspace.perform(.test(false)) }
    }
    .onChange(of: workspace.level) { if workspace.testing, workspace.level > 0.25 { heard = true } }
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
  private func go(_ next: Int) { withAnimation(comfort.still ? nil : .guide) { step = next } }
  private var footer: some View {
    HStack(spacing: 8) {
      Spacer()
      switch step {
      case 4 where workspace.practice == nil:
        Button(strings.text("skip")) { go(5) }.buttonStyle(.quiet)
      case 5 where !workspace.tried.isSuperset(of: Lessons.moves(microphone: byMicrophone)):
        Button(strings.text("skip")) { go(6) }.buttonStyle(.quiet)
      case 6: Button(strings.text("guide.done"), action: finish).buttonStyle(.main).keyboardShortcut(.defaultAction)
      default: Button(strings.text("continue")) { go(step + 1) }.buttonStyle(.main).keyboardShortcut(.defaultAction)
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
