import Contracts
import SwiftUI

/// Where a click in the menu leads.
@MainActor struct Routes {
  var settings: (Section) -> Void = { _ in }
  var guide: () -> Void = {}
  var about: () -> Void = {}
  var close: () -> Void = {}
}

extension Entry {
  /// "Claude", "Not pasted" or both, as the first detail of a row.
  @MainActor func place(_ w: Workspace, _ strings: Localization) -> String {
    switch outcome {
    case nil, .pasted: w.name(app)
    case .recovered: strings.text("recovered")
    default: strings.text("notPasted")
    }
  }
  @MainActor func reason(_ strings: Localization) -> String? {
    switch outcome {
    case .switched: strings.text("reason.switched")
    case .blocked: strings.text("reason.blocked")
    case .cancelled: strings.text("reason.cancelled")
    case .asleep: strings.text("reason.asleep")
    case nil, .pasted, .recovered: nil
    }
  }
  var hasText: Bool { text.contains { !$0.isWhitespace } }
}
extension Workspace {
  func name(_ app: String) -> String { apps[app] ?? app.split(separator: ".").last.map(String.init) ?? app }
  var microphoneName: String? {
    devices.microphones.first { $0.state == .selected || $0.state == .active }?.name
  }
}

/// The menu is the walkie: screen, grille and talk key in the same order as on the device.
struct MenuView: View {
  let workspace: Workspace
  let strings: Localization
  let routes: Routes
  var now: Date?
  private var recent: [Entry] { Array(workspace.history.lazy.filter(\.hasText).prefix(3)) }
  var body: some View {
    Shell(cap: 38) {
      Light(lamp: workspace.capture == .recording ? .rec : .off)
    } title: {
      Text(verbatim: "Talkie").tracking(0.1)
    } trailing: {
      Light(lamp: workspace.lamp)
    } content: {
      VStack(spacing: 10) {
        screen
        Grille().padding(.horizontal, 6.5)
        key
        if !recent.isEmpty || !workspace.recovered.isEmpty { list }
        HStack {
          Button { routes.settings(.vocabulary) } label: {
            Icon("book"); Text(strings.text("vocabulary"))
          }
          Spacer(minLength: 0)
          Button { routes.settings(.history) } label: {
            Icon("clock"); Text(strings.text("history"))
          }
          Spacer(minLength: 0)
          Button { routes.settings(.talk) } label: {
            Icon("gearshape"); Text(strings.text("settings"))
          }
        }
        .buttonStyle(.quiet).padding(.horizontal, 6)
      }
      .padding(10)
    }
    .frame(width: 330).fixedSize(horizontal: false, vertical: true)
  }

  private var screen: some View {
    VStack(alignment: .leading, spacing: 2) {
      if workspace.capture == .recording {
        HStack(spacing: 12) {
          Meter(levels: workspace.levels, width: 130, height: 36)
          Text(strings.text("pill.listening")).type(.glassText).fixedSize()
          Spacer(minLength: 0)
          Elapsed(since: workspace.started)
        }
        .frame(height: 44)
      } else {
        let (title, detail) = message
        Text(title).type(Style.headline.sized(24, line: 28)).lineLimit(1).minimumScaleFactor(0.7)
        Text(detail).type(.caption).soft().fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
    .skin(.screen, Corner(Radius.glass))
    .accessibilityElement(children: .combine)
  }
  private var message: (String, String) {
    if workspace.isBusy { return (strings.text("pill.transcribing"), microphone) }
    switch workspace.missing.first {
    case .microphone: return (strings.text("microphone"), strings.text("permission.microphone"))
    case .accessibility: return (strings.text("accessibility"), strings.text("permission.accessibility"))
    case .model:
      let progress = ModelState(workspace.devices.model, strings)
      return (strings.text("model"), progress.detail)
    case nil: break
    }
    if workspace.devices.link == .disconnected {
      return (strings.text("ready"), strings.text("dji.disconnected"))
    }
    return (strings.text("ready"), microphone)
  }
  private var microphone: String { workspace.microphoneName ?? strings.text("noMicrophone") }

  /// The talk key. When something is missing it becomes the fix.
  @ViewBuilder private var key: some View {
    let busy = workspace.isBusy
    Group {
      switch workspace.missing.first {
      case .microphone: fix("allow") { workspace.perform(.allow(.microphone)) }
      case .accessibility: fix("allow") { workspace.perform(.allow(.accessibility)) }
      case .model:
        let model = ModelState(workspace.devices.model, strings)
        Button(model.action) { workspace.perform(model.pauses ? .pause : .download) }.disabled(!model.enabled)
      case nil:
        Button {
          routes.close()
          workspace.perform(.talk)
        } label: {
          Text(strings.text(workspace.capture == .recording ? "stop" : "talk"))
          if workspace.capture != .recording {
            Text(strings.text("pressKey")).type(Style.caption.sized(11, line: 14, weight: 500)).soft()
          }
        }
        .disabled(busy && workspace.capture != .recording)
      }
    }
    .buttonStyle(Rubber(kind: .main, wide: true))
  }
  private func fix(_ key: String, _ action: @escaping () -> Void) -> some View {
    Button(strings.text(key), action: action)
  }

  private var list: some View {
    Listing {
      if let first = workspace.recovered.first {
        Row(
          title: Text(strings.count("recovered.count", workspace.recovered.count)),
          detail: strings.text("recovered.detail"), oneLine: true, compact: true, lead: { EmptyView() }
        ) {
          Button(strings.text("recover")) { workspace.perform(.recover(first.id)) }.buttonStyle(.quiet)
            .disabled(workspace.recovering != nil)
        }
      }
      ForEach(recent, id: \.audio.id) { entry in
        Row(
          title: Text(entry.text),
          detail: entry.place(workspace, strings) + " · " + strings.ago(entry.date, now: now ?? Date()),
          oneLine: true, compact: true, lead: { EmptyView() }
        ) {
          CopyButton(strings: strings) { workspace.perform(.copyEntry(entry.audio.id)) }
        }
        .contentShape(Rectangle())
        .onTapGesture { routes.settings(.history) }
        .accessibilityAction(named: strings.text("history")) { routes.settings(.history) }
      }
    }
  }
}

/// Real download progress in words, shared by the menu, the guide and settings.
@MainActor struct ModelState {
  var detail = "", action = ""
  var fraction: Double?
  var pauses = false, enabled = true, ready = false
  init(_ model: ModelProgress, _ strings: Localization) {
    action = strings.text("download")
    switch model {
    case .missing: detail = strings.text("model.missing")
    case .failed: detail = strings.text("downloadError")
    case .downloading(let received, let total):
      let whole = total ?? 632_314_500
      detail = strings.text("model.progress", String(received / 1_000_000), String(whole / 1_000_000))
      fraction = min(1, Double(received) / Double(max(1, whole)))
      (action, pauses) = (strings.text("pause"), true)
    case .verifying: (detail, action, enabled) = (strings.text("verifying"), strings.text("verifying"), false)
    case .preparing: (detail, action, enabled) = (strings.text("pill.preparing"), strings.text("pill.preparing"), false)
    case .ready: (detail, enabled, ready) = (strings.text("model.ready"), false, true)
    }
  }
}
struct Progress: View {
  let fraction: Double
  let label: String
  var body: some View {
    GeometryReader { space in
      Capsule().fill(Tint.ink.color).frame(width: max(6, (space.size.width - 4) * fraction), height: 4)
        .offset(x: 2, y: 2)
    }
    .frame(height: 8).skin(.track, .capsule)
    .accessibilityElement().accessibilityLabel(label)
    .accessibilityValue("\(Int(fraction * 100))%")
  }
}
