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

/// Four steps to the first dictation: what it is, permissions, try it, done.
struct GuideView: View {
  let workspace: Workspace
  let strings: Localization
  let finish: () -> Void
  @State var step: Int
  @State private var walkie: CGImage?
  init(_ workspace: Workspace, _ strings: Localization, step: Int = 1, finish: @escaping () -> Void) {
    self.workspace = workspace
    self.strings = strings
    self.finish = finish
    _step = State(initialValue: step)
    _walkie = State(initialValue: Walkie.load())
  }
  var body: some View {
    Shell {
      WindowButtons()
    } title: {
      Text(verbatim: "Talkie").tracking(0.1)
    } trailing: {
      Text(verbatim: "\(step) / 4").type(Style.caption.sized(11, line: 14, weight: 600)).soft()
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
        case 3: practice
        default: accessory
        }
        footer.frame(maxHeight: .infinity, alignment: .bottom)
      }
      .padding(14)
    }
    .frame(width: 520)
    .onChange(of: step, initial: true) { workspace.perform(.practice(step == 3)) }
  }
  private var hero: some View {
    ZStack(alignment: .bottom) {
      if step == 1 {
        Text(verbatim: "Talkie").type(.wordmark).foregroundStyle(Tint.glass.color)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
          .padding(.leading, 24).padding(.bottom, 20)
      }
      if let walkie {
        Image(decorative: walkie, scale: 2).resizable().interpolation(.high).scaledToFit()
          .frame(height: step == 2 ? 204 : 236)
          .shadow(color: Tint.walkieShadow.color, radius: 11, x: 14, y: 18)
          .padding(.bottom, step == 2 ? -46 : -52)
          .offset(x: step == 1 ? 90 : 0)
      }
    }
    .frame(maxWidth: .infinity).frame(height: step == 2 ? 174 : 210, alignment: .bottom)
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
      if let state = PillState(workspace) {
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
  private var accessory: some View {
    Listing(radius: Radius.inset) {
      Row(
        title: Text(strings.text("dji")), detail: strings.text("dji.detail"), strong: true,
        lead: { BluetoothIcon().offset(y: -2) }
      ) {
        if workspace.preferences.dji {
          HStack(spacing: 8) {
            if case .connected = workspace.devices.link { Light(lamp: .link) }
            Text(strings.text(linked ? "dji.connected" : "dji.searching")).type(.body).soft()
          }
        } else {
          Button(strings.text("dji.setup")) { workspace.perform(.dji(true)) }.buttonStyle(.rubber)
        }
      }
    }
  }
  private var linked: Bool { if case .connected = workspace.devices.link { true } else { false } }
  private var footer: some View {
    HStack(spacing: 8) {
      Spacer()
      switch step {
      case 3 where workspace.practice == nil:
        Button(strings.text("skip")) { step = 4 }.buttonStyle(.quiet)
      case 4: Button(strings.text("guide.done"), action: finish).buttonStyle(.main).keyboardShortcut(.defaultAction)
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
