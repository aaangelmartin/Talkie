import Contracts
import SwiftUI

extension Workspace {
  /// The status light: dark when something is missing, blue with a DJI connected.
  var lamp: Lamp {
    if !missing.isEmpty { return .off }
    if case .connected = devices.link { return .link }
    return .ready
  }
  enum Missing { case microphone, accessibility, model }
  /// What dictation still needs, in the order to fix it.
  var missing: [Missing] {
    var result = [Missing]()
    if devices.grants[.microphone, default: .allowed] != .allowed { result.append(.microphone) }
    if devices.grants[.accessibility, default: .allowed] != .allowed { result.append(.accessibility) }
    switch devices.model {
    case .ready, .preparing: break
    default: result.append(.model)
    }
    return result
  }
  var isBusy: Bool { capture == .closing || capture == .opening || isDelivering }
}

/// What the pill says. A pure function of the workspace, so every state can be drawn and tested.
public struct PillState: Equatable, Sendable {
  enum Tap: Sendable { case talk, send, none }
  var recording = false
  /// Nothing to say: the small pill that waits between dictations.
  var resting = false
  /// There is something to throw away.
  var cancels = false
  var icon: String?
  /// Localization key.
  var text: String
  var lamp = Lamp.ready
  var tap = Tap.talk
  /// Seconds before it leaves by itself. Nil stays until the user answers.
  var stays: Double?

  @MainActor init?(_ w: Workspace) {
    text = ""
    lamp = w.lamp
    if w.capture == .recording {
      (recording, cancels) = (true, true)
      text = "pill.listening"
    } else if w.capture == .opening {
      text = "pill.preparing"
      tap = .none
    } else if w.isBusy, w.notice != .disconnected {
      text = w.devices.model == .preparing ? "pill.preparing" : "pill.transcribing"
      (tap, cancels) = (.none, true)
    } else if let notice = w.notice {
      text = "pill." + notice.rawValue
      switch notice {
      case .pasted: (icon, stays) = ("checkmark", 0.9)
      case .sent: (icon, stays) = ("return", 0.9)
      case .cancelled: (icon, stays) = ("xmark", 0.9)
      case .deleted: (icon, stays) = ("checkmark", 0.9)
      // Nothing to recover and nothing to answer, but four words take longer to read than one.
      case .silence: (icon, stays) = ("mic", 2.5)
      case .undeletable, .field, .unsaved, .rewriteTimeout, .rewriteLength, .rewriteUnavailable:
        (icon, stays) = ("exclamationmark.triangle", 2.5)
      case .confirm: (icon, tap) = ("return", .send)
      case .saved: (icon, stays) = ("square.on.square", 4)
      case .disconnected: (icon, lamp) = ("exclamationmark.triangle", .off)
      case .microphone, .untranscribed, .model: icon = "exclamationmark.triangle"
      }
    } else if w.preferences.alwaysPill {
      (resting, text) = (true, "ready")
    } else {
      return nil
    }
  }
}

func clock(_ seconds: Int) -> String { "\(seconds / 60):" + String(format: "%02d", seconds % 60) }

/// Seconds since the recording began. It ticks once a second and only while on screen.
struct Elapsed: View {
  let since: Date?
  var body: some View {
    TimelineView(.periodic(from: since ?? .distantPast, by: 1)) { moment in
      Text(clock(max(0, Int(moment.date.timeIntervalSince(since ?? moment.date) + 0.05))))
        .monospacedDigit().type(.glassTime).soft()
        .frame(minWidth: 26, alignment: .trailing).fixedSize()
    }
    .accessibilityHidden(true)
  }
}

/// The key on the side of the walkie: 3.49 by 6.44, with a slot of 27% by 65%. Never round.
struct TalkKey: View {
  let label: String
  let active: Bool
  let action: () -> Void
  private struct Look: ButtonStyle {
    let active: Bool
    func makeBody(configuration: Configuration) -> some View {
      Color.clear.frame(width: 5.4, height: 23.4)
        .skin(.talkSlot, .capsule).opacity(active ? 1 : 0.35)
        .frame(width: 20, height: 36)
        .skin(configuration.isPressed
          ? Finish(tile: .grain, paints: Finish.talk.paints, shades: Finish.talkPressed.shades) : .talk,
          .capsule, control: true)
        .contentShape(Capsule())
        .ring(.capsule)
    }
  }
  var body: some View {
    Button(action: action) { Text(label) }.buttonStyle(Look(active: active))
      .disabled(!active).accessibilityLabel(label)
  }
}

struct PillHead: View {
  let recording: Bool
  let lamp: Lamp
  var body: some View {
    ZStack {
      HStack { Light(lamp: recording ? .rec : .off); Spacer(minLength: 0); Light(lamp: lamp) }
      Text(verbatim: "Talkie").type(Style.bodyStrong.sized(10, line: 12)).tracking(0.2)
    }
    .padding(.horizontal, 11).frame(height: 20)
  }
}
struct PillShell<Face: View>: View {
  let recording: Bool
  let lamp: Lamp
  @ViewBuilder let face: Face
  var body: some View {
    VStack(spacing: 0) {
      PillHead(recording: recording, lamp: lamp)
      face.padding(5)
    }
    .fixedSize().background { Case(body: .pillBody, plate: .pillPlate, radius: Radius.pill, cap: 20) }
  }
}

struct PillView: View {
  let state: PillState
  let workspace: Workspace
  let strings: Localization
  /// A click on the screen answers what stays: it opens the history or puts the pill away.
  var answer: () -> Void = {}
  @Environment(\.comfort) private var comfort
  var body: some View {
    PillShell(recording: state.recording, lamp: state.lamp) {
      HStack(spacing: 5) {
        HStack(spacing: 12) {
          if state.recording || state.resting { Meter(levels: workspace.levels) }
          if let icon = state.icon { Icon(icon).soft() }
          if !state.resting { Text(strings.text(state.text)).type(.glassText).fixedSize() }
          if state.recording { Elapsed(since: workspace.started) }
        }
        .id(state.text)
        .transition(.opacity.animation(comfort.still ? nil : .easeOut(duration: Time.swap)))
        .padding(.leading, 14).padding(.trailing, state.cancels ? 32 : 14).frame(minHeight: 36)
        .skin(.glass, Corner(Radius.inset))
        .contentShape(Rectangle())
        .onTapGesture { if state.icon != nil { answer() } }
        .accessibilityElement(children: .combine).accessibilityLabel(strings.text(state.text))
        .accessibilityAddTraits(.updatesFrequently)
        .overlay(alignment: .trailing) {
          if state.cancels {
            Button { workspace.perform(.cancel) } label: {
              Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).soft()
                .frame(width: 26, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.trailing, 4)
            .help(strings.text("cancel") + " (esc)").accessibilityLabel(strings.text("cancel"))
          }
        }
        TalkKey(
          label: strings.text(state.recording ? "stop" : state.tap == .send ? "send" : "talk"),
          active: state.tap != .none
        ) {
          workspace.perform(state.tap == .send ? .send : .talk)
        }
        .padding(.leading, 3).padding(.trailing, 2)
      }
    }
  }
}

/// The pill opens to show the rewritten text before touching the user's.
struct ProposalView: View {
  let proposal: Proposal
  let workspace: Workspace
  let strings: Localization
  var body: some View {
    PillShell(recording: false, lamp: workspace.lamp) {
      VStack(spacing: 5) {
        VStack(alignment: .leading, spacing: 6) {
          Text(strings.text("suggestion")).type(.glassTime).soft()
          ScrollView {
            Text(proposal.replacement).type(Style.body.sized(14, line: 20))
              .frame(maxWidth: .infinity, alignment: .leading).textSelection(.disabled)
          }
          .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 200).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .skin(.glass, Corner(Radius.inset))
        if proposal.copyOnly {
          Text(strings.text("pill.copyOnly")).type(.glassTime)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.top, 5)
        }
        HStack(spacing: 8) {
          if proposal.copyOnly {
            Spacer(minLength: 0)
            Button(strings.text("discard")) { workspace.perform(.discard) }.buttonStyle(.quiet)
            Button(strings.text("copy")) { workspace.perform(.copy) }.buttonStyle(.main)
          } else {
            Text(strings.text("pill.replace")).type(.glassTime)
            Spacer(minLength: 0)
            TalkKey(label: strings.text("replace"), active: true) { workspace.perform(.accept) }
              .padding(.leading, 3).padding(.trailing, 2)
          }
        }
        .padding(.leading, 14)
      }
      .frame(width: 382)
    }
    .accessibilityElement(children: .contain).accessibilityLabel(strings.text("suggestion"))
  }
}
