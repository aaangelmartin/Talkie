import Contracts
import SwiftUI

/// What to press next. One move at a time, and the keyboard apart from the microphone, because
/// nobody uses both at once.
@MainActor struct Lessons {
  let microphone, talking: Bool
  let current: Lesson?
  init(_ workspace: Workspace, microphone: Bool) {
    self.microphone = microphone
    talking = workspace.capture == .recording || workspace.capture == .opening
    current = Self.moves(microphone: microphone).first { !workspace.tried.contains($0) }
  }
  static func linked(_ w: Workspace) -> Bool { if case .connected = w.devices.link { true } else { false } }
  /// From the keyboard, Return sends as always: there is nothing to learn.
  static func moves(microphone: Bool) -> [Lesson] { microphone ? [.talk, .send, .cancel] : [.talk, .cancel] }
  var instruction: String {
    guard let current else { return "lesson.done" }
    return "lesson.\(microphone ? "mic" : "key").\(current.rawValue)." + (talking ? "2" : "1")
  }
  var detail: String { current.map { "lesson.\($0.rawValue).detail" } ?? "lesson.done.detail" }
  /// Link cancels while talking and sends once the words are written.
  var usesLink: Bool { current == .cancel ? talking : current == .send && !talking }
}

/// How far the user has got.
struct LessonSteps: View {
  let workspace: Workspace
  let strings: Localization
  let microphone: Bool
  var body: some View {
    let current = Lessons(workspace, microphone: microphone).current
    HStack(spacing: 20) {
      ForEach(Lessons.moves(microphone: microphone), id: \.self) { item in
        let done = workspace.tried.contains(item)
        HStack(spacing: 6) {
          Icon(done ? "checkmark.circle.fill" : item == current ? "circle.inset.filled" : "circle")
            .foregroundStyle((done ? Tint.ready : item == current ? .talk : .inkSoft).color)
          Text(strings.text("lesson." + item.rawValue)).type(.bodyStrong)
            .foregroundStyle((item == current ? Tint.ink : .inkSoft).color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? strings.text("lesson.done") : "")
      }
    }
    .padding(.horizontal, 10)
    // Asking to press again belongs to real apps. Here the move is already learnt.
    .onChange(of: workspace.notice) { if workspace.notice == .confirm { workspace.perform(.dismissNotice) } }
  }
}

/// A line of light around the key to press. It breathes unless motion is reduced.
struct Halo<Outline: Shape>: View {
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
