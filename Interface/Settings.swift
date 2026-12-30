import AppKit
import Contracts
import SwiftUI

public enum Section: String, CaseIterable, Sendable {
  case talk, vocabulary, text, apps, dji, privacy, about
}

/// Scrolls only when the content is taller than the window.
struct Pane<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) { content }.padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize).scrollIndicators(.automatic)
  }
}

/// The section on screen, kept outside the view so the menu can change it.
@MainActor @Observable final class Place {
  var section = Section.talk
}

struct SettingsView: View {
  let workspace: Workspace
  let strings: Localization
  let routes: Routes
  let place: Place
  var now: Date?
  var body: some View {
    Shell {
      EmptyView()
    } title: {
      Text(strings.text("settings"))
    } trailing: {
      Light(lamp: workspace.capture == .recording ? .rec : workspace.lamp)
    } content: {
      HStack(spacing: 0) {
        sidebar
        Pane {
          switch place.section {
          case .talk: TalkSection(workspace: workspace, strings: strings)
          case .vocabulary: VocabularySection(workspace: workspace, strings: strings, now: now)
          case .text: TextSection(workspace: workspace, strings: strings)
          case .apps: AppsSection(workspace: workspace, strings: strings)
          case .dji: DJISection(workspace: workspace, strings: strings)
          case .privacy: PrivacySection(workspace: workspace, strings: strings, routes: routes)
          case .about: AboutSection(strings: strings, routes: routes)
          }
        }
        .id(place.section)
      }
    }
  }
  private var sidebar: some View {
    VStack(spacing: 3) {
      ForEach(Section.allCases, id: \.self) { item in
        let selected = item == place.section
        Button { place.section = item } label: {
          Text(strings.text("section." + item.rawValue)).type(.bodyStrong)
            .foregroundStyle(selected ? Tint.ink.color : Tint.inkSoft.color)
            .shadow(color: Tint.sidebarShadow.color, radius: 0.5, y: 1)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if selected { Skin(finish: .section, shape: Corner(Radius.glass)) } }
        }
        .buttonStyle(Bare(shape: Corner(Radius.glass)))
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
      Spacer(minLength: 0)
    }
    .padding(10).frame(width: 168)
    .background {
      Skin(finish: .pebble, shape: .sidebar).compositingGroup().clipShape(Corner.sidebar)
    }
    .overlay(alignment: .trailing) {
      HStack(spacing: 0) {
        Tint.groove.color.frame(width: 1)
        Tint.rowLight.color.frame(width: 1)
      }
      .offset(x: 2).accessibilityHidden(true)
    }
    .zIndex(1)
    .accessibilityElement(children: .contain).accessibilityLabel(strings.text("settings"))
  }
}

struct TalkSection: View {
  let workspace: Workspace
  let strings: Localization
  var body: some View {
    let live = workspace.testing || workspace.capture == .recording
    HStack(spacing: 14) {
      Circle().fill((live ? Tint.rec : .glassOff).color).frame(width: 8, height: 8)
      Meter(levels: workspace.levels, width: 150, height: 38)
      Text(strings.text(live ? "pill.listening" : "ready")).type(.glassText).lineLimit(1)
      Spacer(minLength: 0)
      Button(strings.text("test")) { workspace.perform(.test(!workspace.testing)) }
        .buttonStyle(.rubber).disabled(workspace.capture != .idle || workspace.isBusy)
        .accessibilityLabel(strings.text(workspace.testing ? "test.stop" : "test.microphone"))
    }
    .padding(.horizontal, 18).padding(.vertical, 14)
    .skin(.screen, Corner(Radius.inset))
    Listing(radius: Radius.inset) {
      Row(strings.text("language")) {
        Segments(
          label: strings.text("language"),
          options: [(InterfaceLanguage.english, "English"), (.spanish, "Español")],
          selection: strings.code == "es" ? .spanish : .english
        ) { workspace.perform(.language($0)) }
      }
      Row(strings.text("key"), detail: strings.text("key.detail")) {
        KeyCap(text: strings.text("key.name"), down: workspace.held)
      }
      Row(strings.text("microphone")) {
        let names = workspace.devices.microphones.map { (Optional($0.id), $0.name) }
        Select(
          label: strings.text("microphone"), options: [(nil, strings.text("automatic"))] + names,
          selection: .some(workspace.preferences.microphone), placeholder: strings.text("noMicrophone")
        ) { workspace.perform(.microphone($0)) }
      }
      Row(strings.text("sounds")) {
        Switch(label: strings.text("sounds"), on: workspace.preferences.sounds) { workspace.perform(.sounds($0)) }
      }
      Row(strings.text("alwaysPill"), detail: strings.text("alwaysPill.detail")) {
        Switch(label: strings.text("alwaysPill"), on: workspace.preferences.alwaysPill) { workspace.perform(.alwaysPill($0)) }
      }
      Row(strings.text("login"), detail: workspace.loginApproval ? strings.text("approval") : nil) {
        Switch(label: strings.text("login"), on: workspace.preferences.openAtLogin) { workspace.perform(.login($0)) }
      }
    }
  }
}

struct VocabularySection: View {
  let workspace: Workspace
  let strings: Localization
  var now: Date?
  @State private var word = ""
  @State private var sound = ""
  private var trimmed: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }
  private func add() {
    guard !trimmed.isEmpty else { return }
    let spoken = sound.trimmingCharacters(in: .whitespacesAndNewlines)
    workspace.perform(.add(Term(trimmed, source: .manual, spoken: spoken.isEmpty ? [] : [spoken])))
    (word, sound) = ("", "")
  }
  var body: some View {
    HStack(spacing: 10) {
      Field(label: strings.text("vocabulary.word"), text: $word, width: nil, submit: add)
      Field(label: strings.text("vocabulary.sound"), text: $sound, width: nil, submit: add)
      Button(strings.text("add"), action: add).buttonStyle(.main).disabled(trimmed.isEmpty)
    }
    if workspace.terms.isEmpty {
      Text(strings.text("vocabulary.empty")).type(.body).soft().padding(.horizontal, 14)
    } else {
      Listing(radius: Radius.inset) {
        ForEach(workspace.terms, id: \.word) { term in
          Row(term.word, detail: detail(term), strong: true) {
            Button(strings.text(term.source == .learned ? "forget" : "remove")) {
              workspace.perform(.forget(term.word))
            }
            .buttonStyle(.quiet).accessibilityHint(term.word)
          }
        }
      }
    }
  }
  /// Counted from the dictations that are still in history, never estimated.
  private func detail(_ term: Term) -> String {
    if term.source == .learned, let date = workspace.learned[term.word] {
      return strings.text("vocabulary.learned") + " · " + strings.ago(date, now: now ?? Date())
    }
    let uses = workspace.history.count { $0.text.localizedCaseInsensitiveContains(term.word) }
    let origin = strings.text(term.source == .learned ? "vocabulary.learned" : "vocabulary.yours")
    if term.source != .learned, let sound = term.spoken.first {
      return strings.text("vocabulary.sounds", sound)
    }
    return uses > 0 ? origin + " · " + strings.count("vocabulary.used", uses) : origin
  }
}

struct TextSection: View {
  let workspace: Workspace
  let strings: Localization
  @State private var name = ""
  @State private var text = ""
  private func add() {
    let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty, !text.isEmpty else { return }
    workspace.perform(.snippet(key, text))
    (name, text) = ("", "")
  }
  var body: some View {
    Listing(radius: Radius.inset) {
      Row(strings.text("literal"), detail: strings.text("literal.detail")) {
        Switch(label: strings.text("literal"), on: workspace.preferences.literal) { workspace.perform(.literal($0)) }
      }
      if workspace.devices.languageLimited {
        Row(strings.text("language.limited"), detail: strings.text("language.limited.detail")) {
          Button(strings.text("language.retry")) { workspace.perform(.reloadLists) }.buttonStyle(.rubber)
        }
      }
    }
    Text(strings.text("snippets")).type(.heading).padding(.horizontal, 14).accessibilityAddTraits(.isHeader)
    HStack(spacing: 10) {
      Field(label: strings.text("snippets.name"), text: $name, width: 150, submit: add)
      Field(label: strings.text("snippets.text"), text: $text, width: nil, submit: add)
      Button(strings.text("add"), action: add).buttonStyle(.main).disabled(name.isEmpty || text.isEmpty)
    }
    if !workspace.preferences.snippets.isEmpty {
      Listing(radius: Radius.inset) {
        ForEach(workspace.preferences.snippets.sorted { $0.key < $1.key }, id: \.key) { name, text in
          Row(name, detail: text, strong: true) {
            Button(strings.text("remove")) { workspace.perform(.snippet(name, nil)) }.buttonStyle(.quiet)
              .accessibilityHint(name)
          }
        }
      }
    }
  }
}

struct AppsSection: View {
  let workspace: Workspace
  let strings: Localization
  @State private var confirming: String?
  private static let styles = ["standard", "casual", "terminal", "literal"]
  private static let never = "never"
  private var configured: [String] {
    let p = workspace.preferences
    return Set(p.styles.keys).union(p.excluded).union(p.autoSend)
      .sorted { workspace.name($0).localizedStandardCompare(workspace.name($1)) == .orderedAscending }
  }
  private var available: [(String, String)] {
    let known = Set(configured)
    let recent = workspace.apps.filter { !known.contains($0.key) && $0.key != Bundle.main.bundleIdentifier }
    return recent.map { ($0.key, $0.value) }
      .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
  }
  var body: some View {
    HStack {
      Text(strings.text("apps.detail")).type(.body).soft().fixedSize(horizontal: false, vertical: true)
      Spacer()
      Select(
        label: strings.text("apps.add"), options: available, selection: nil,
        placeholder: strings.text("apps.add")
      ) { workspace.perform(.style(app: $0, "standard")) }
      .disabled(available.isEmpty)
    }
    .padding(.leading, 14)
    ForEach(configured, id: \.self) { app in
      let excluded = workspace.preferences.excluded.contains(app)
      Listing(radius: Radius.inset) {
        Row(workspace.name(app), strong: true) {
          Select(
            label: workspace.name(app),
            options: Self.styles.map { ($0, strings.text("style." + $0)) } + [(Self.never, strings.text("apps.never"))],
            selection: excluded ? Self.never : workspace.preferences.styles[app] ?? "standard"
          ) { choice in
            workspace.perform(.exclude(app: app, choice == Self.never))
            if choice != Self.never { workspace.perform(.style(app: app, choice)) }
          }
          Button { workspace.perform(.forgetApp(app)) } label: { Icon("xmark", size: 11) }.buttonStyle(.quiet)
            .accessibilityLabel(strings.text("remove") + " " + workspace.name(app))
        }
        if !excluded { sending(app) }
      }
    }
  }
  @ViewBuilder private func sending(_ app: String) -> some View {
    let on = workspace.preferences.autoSend.contains(app)
    Row(
      strings.text("apps.send"),
      detail: on || confirming == app ? nil : strings.text("apps.send.off")
    ) {
      Switch(label: strings.text("apps.send") + ", " + workspace.name(app), on: on) { value in
        if value { confirming = app } else { workspace.perform(.autoSend(app: app, false)) }
      }
    }
    if on || confirming == app {
      HStack(spacing: 12) {
        Icon("exclamationmark.triangle").foregroundStyle(Tint.danger.color)
        Text(strings.text(on ? "apps.send.on" : "apps.send.warning")).type(.caption)
          .foregroundStyle(Tint.danger.color).fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        if !on {
          Button(strings.text("cancel")) { confirming = nil }.buttonStyle(.quiet)
          Button(strings.text("apps.send.confirm")) {
            confirming = nil
            workspace.perform(.autoSend(app: app, true))
          }
          .buttonStyle(.rubber)
        }
      }
      .padding(.horizontal, 14).padding(.vertical, 8)
    }
  }
}

struct DJISection: View {
  let workspace: Workspace
  let strings: Localization
  var body: some View {
    let on = workspace.preferences.dji
    Listing(radius: Radius.inset) {
      Row(strings.text("dji"), detail: strings.text("dji.detail")) {
        Switch(label: strings.text("dji"), on: on) { workspace.perform(.dji($0)) }
      }
      if on {
        Row(strings.text("dji.link"), detail: strings.text(workspace.devices.link.key)) {
          if case .connected = workspace.devices.link { Light(lamp: .link) } else { Light(lamp: .off) }
        }
        PermissionRow(permission: .bluetooth, workspace: workspace, strings: strings)
      }
    }
    if on {
      Listing(radius: Radius.inset) {
        Row(strings.text("dji.orange"), detail: strings.text("dji.orange.hold")) { Text(strings.text("dji.orange.does")).type(.body).soft() }
        Row(strings.text("dji.pair")) { Text(strings.text("dji.pair.does")).type(.body).soft() }
      }
    }
  }
}

extension DJILink {
  var key: String {
    switch self {
    case .disabled, .searching: "dji.searching"
    case .busy: "dji.busy"
    case .permissionRequired: "dji.permission"
    case .connecting: "dji.connecting"
    case .connected: "dji.connected"
    case .disconnected: "dji.disconnected"
    case .failed: "dji.failed"
    }
  }
}

struct PermissionRow: View {
  let permission: Permission
  let workspace: Workspace
  let strings: Localization
  var main = false
  var body: some View {
    Row(
      title: Text(strings.text(permission.rawValue)), detail: strings.text("permission." + permission.rawValue),
      strong: true,
      lead: {
        Group {
          switch permission {
          case .microphone: Icon("mic")
          case .accessibility: Icon("return")
          case .bluetooth: BluetoothIcon()
          }
        }
        .offset(y: -2)
      }
    ) {
      switch workspace.devices.grants[permission, default: .unasked] {
      case .allowed:
        HStack(spacing: 4) { Icon("checkmark"); Text(strings.text("allowed")).type(.body) }
          .accessibilityElement(children: .combine)
      case .unasked, .denied:
        let setUp = permission == .bluetooth && !workspace.preferences.dji
        Button(strings.text(setUp ? "dji.setup" : "allow")) {
          workspace.perform(setUp ? .dji(true) : .allow(permission))
        }
          .buttonStyle(Rubber(kind: main ? .main : .regular))
          .accessibilityHint(strings.text(permission.rawValue))
      }
    }
  }
}

struct PrivacySection: View {
  let workspace: Workspace
  let strings: Localization
  let routes: Routes
  @State private var clearing = false
  var body: some View {
    Listing(radius: Radius.inset) {
      Row(strings.text("privacy.local"), detail: strings.text("privacy.local.detail")) { EmptyView() }
      PermissionRow(permission: .microphone, workspace: workspace, strings: strings)
      PermissionRow(permission: .accessibility, workspace: workspace, strings: strings)
      if workspace.preferences.dji {
        PermissionRow(permission: .bluetooth, workspace: workspace, strings: strings)
      }
    }
    Listing(radius: Radius.inset) {
      Row(strings.text("history"), detail: strings.text("privacy.audio")) {
        Button(strings.text("history.open")) { routes.history() }.buttonStyle(.rubber)
      }
      ClearRow(workspace: workspace, strings: strings)
    }
  }
}
/// Who makes Talkie and where it lives.
struct AboutSection: View {
  let strings: Localization
  let routes: Routes
  @State private var icon = NSImage(contentsOf: Brand.resources.appendingPathComponent("Talkie.icns"))
  var body: some View {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
    HStack(spacing: 16) {
      if let icon { Image(nsImage: icon).resizable().frame(width: 84, height: 84).accessibilityHidden(true) }
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: "Talkie").type(.wordmark)
        Text(strings.text("guide.title.1") + " · " + strings.text("version", version)).type(.body).soft()
      }
    }
    .padding(.horizontal, 6)
    Listing(radius: Radius.inset) {
      Row(strings.text("about.author"), detail: Links.website.host() ?? "", strong: true) { link("about.website", Links.website) }
      Row(strings.text("about.source"), detail: strings.text("about.source.detail"), strong: true) { link("about.github", Links.repository) }
      Row(strings.text("about.issue"), detail: strings.text("about.issue.detail"), strong: true) { link("about.report", Links.issues) }
      Row(strings.text("about.credits"), detail: strings.text("about.object"), strong: true) {
        Button(strings.text("about.open")) { routes.about() }.buttonStyle(.rubber)
      }
    }
  }
  private func link(_ key: String, _ url: URL) -> some View {
    Button {
      NSWorkspace.shared.open(url)
    } label: {
      Text(strings.text(key))
      Icon("arrow.up.right")
    }
    .buttonStyle(.rubber).accessibilityAddTraits(.isLink)
  }
}
/// Clearing asks once more in the same place.
struct ClearRow: View {
  let workspace: Workspace
  let strings: Localization
  @State private var asking = false
  var body: some View {
    let count = workspace.history.count
    Row(strings.text("history.clear"), detail: strings.count("history.count", count)) {
      if asking {
        Button(strings.text("cancel")) { asking = false }.buttonStyle(.quiet)
        Button(strings.text("history.clear.confirm")) {
          asking = false
          workspace.perform(.clearHistory)
        }
        .buttonStyle(.danger)
      } else {
        Button(strings.text("history.clear")) { asking = true }.buttonStyle(.danger).disabled(count == 0)
      }
    }
  }
}
