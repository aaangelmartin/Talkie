import AppKit
import Contracts
import SwiftUI

/// One move at a time, with the very key to press lit up. The keyboard and the microphone are
/// taught apart, because nobody uses both hands at once.
struct LessonView: View {
  let workspace: Workspace
  let strings: Localization
  @Binding var microphone: Bool
  @State private var picture = NSImage(contentsOf: Brand.resources.appendingPathComponent("walkie-side.png"))
  @Environment(\.comfort) private var comfort
  static func linked(_ w: Workspace) -> Bool { if case .connected = w.devices.link { true } else { false } }
  private var talking: Bool { workspace.capture == .recording || workspace.capture == .opening }
  /// From the keyboard, Return sends as always: there is nothing to learn.
  static func moves(microphone: Bool) -> [Lesson] { microphone ? [.talk, .send, .cancel] : [.talk, .cancel] }
  private var moves: [Lesson] { Self.moves(microphone: microphone) }
  private var lesson: Lesson? { moves.first { !workspace.tried.contains($0) } }
  private var instruction: String {
    guard let lesson else { return "lesson.done" }
    return "lesson.\(microphone ? "mic" : "key").\(lesson.rawValue)." + (talking ? "2" : "1")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      stage
      VStack(alignment: .leading, spacing: 6) {
        Text(strings.text(instruction)).type(.headline).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits([.isHeader, .updatesFrequently])
        Text(strings.text(lesson.map { "lesson.\($0.rawValue).detail" } ?? "lesson.done.detail")).type(.body).soft()
      }
      .padding(.horizontal, 10)
      HStack(spacing: 8) { ForEach(moves, id: \.self, content: chip) }.padding(.horizontal, 10)
    }
    // Asking to press again belongs to real apps. Here the move is already learnt.
    .onChange(of: workspace.notice) { if workspace.notice == .confirm { workspace.perform(.dismissNotice) } }
  }

  private var stage: some View {
    ZStack {
      if microphone { side } else { keys }
    }
    .frame(maxWidth: .infinity).frame(height: 288)
    .overlay(alignment: microphone ? .bottomTrailing : .bottom) {
      if let state = PillState(workspace), !state.resting {
        PillView(state: state, workspace: workspace, strings: strings)
          .skin(Finish.pillBody.halo, Corner(Radius.pill), floats: true)
          .scaleEffect(0.8, anchor: microphone ? .bottomTrailing : .bottom).padding(14)
      }
    }
    .overlay(alignment: .topTrailing) {
      if Self.linked(workspace) {
        Segments(
          label: strings.text("lesson.with"),
          options: [(true, strings.text("dji")), (false, strings.text("lesson.keyboard"))], selection: microphone
        ) {
          microphone = $0
          workspace.tried = []
        }
        .padding(12)
      }
    }
    .clipShape(Corner(Radius.inset)).skin(.hero, Corner(Radius.inset))
  }

  /// The walkie from the side of its two buttons. Positions are fractions of the picture.
  private var side: some View {
    // Link cancels while talking and sends once the words are written.
    let link = lesson == .cancel ? talking : lesson == .send && !talking
    let size: CGFloat = 292
    return ZStack(alignment: .topLeading) {
      if let picture { Image(nsImage: picture).resizable().interpolation(.high).frame(width: size, height: size) }
      if lesson != nil {
        if !link { ring(CGRect(x: 0.722, y: 0.630, width: 0.112, height: 0.216), size) }
        if link { ring(CGRect(x: 0.721, y: 0.850, width: 0.112, height: 0.166), size) }
      }
    }
    .frame(width: size, height: size)
    .shadow(color: Tint.walkieShadow.color, radius: 11, x: 14, y: 14)
    .offset(x: -134, y: -2)
    .accessibilityHidden(true)
  }
  private func ring(_ place: CGRect, _ size: CGFloat) -> some View {
    Halo(shape: Capsule(), still: comfort.still)
      .frame(width: place.width * size, height: place.height * size)
      .offset(x: (place.minX - place.width / 2) * size, y: (place.minY - place.height / 2) * size)
  }

  private var keys: some View {
    HStack(spacing: 22) {
      if lesson == .cancel && talking {
        key("esc", down: false)
      } else {
        key(strings.text("key.name"), down: workspace.held)
      }
    }
    // Room for the pill below.
    .offset(y: PillState(workspace).map { $0.resting } ?? true ? 0 : -36)
    .accessibilityHidden(true)
  }
  private func key(_ text: String, down: Bool) -> some View {
    Text(text).type(.bodyStrong.sized(20, line: 24)).fixedSize().padding(.horizontal, 26)
      .frame(minWidth: 84, minHeight: 76)
      .skin(down ? .keyCapDown : .keyCap, Corner(Radius.glass), control: true)
      .overlay { if lesson != nil { Halo(shape: Corner(Radius.glass + 5), still: comfort.still).padding(-5) } }
      .offset(y: down ? 1.5 : 0)
  }

  private func chip(_ item: Lesson) -> some View {
    let done = workspace.tried.contains(item)
    return HStack(spacing: 6) {
      Icon(done ? "checkmark.circle.fill" : item == lesson ? "circle.inset.filled" : "circle")
        .foregroundStyle((done ? Tint.ready : item == lesson ? .talk : .inkSoft).color)
      Text(strings.text("lesson." + item.rawValue)).type(.bodyStrong)
        .foregroundStyle((item == lesson ? Tint.ink : .inkSoft).color)
    }
    .padding(.trailing, 12)
    .accessibilityElement(children: .combine)
    .accessibilityValue(done ? strings.text("lesson.done") : "")
  }
}

/// A line of light around the key to press. It breathes unless motion is reduced.
private struct Halo<Outline: Shape>: View {
  let shape: Outline
  let still: Bool
  @State private var wide = false
  var body: some View {
    shape.stroke(Tint.ink.color, lineWidth: 3)
      .scaleEffect(wide ? 1.07 : 1).opacity(wide ? 0.45 : 1)
      .animation(still ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: wide)
      .onAppear { wide = !still }
  }
}
