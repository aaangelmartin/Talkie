import Contracts
import ImageIO
import SwiftUI

/// The walkie turning from one side to the other: thirty frames of the 3D model in one file.
/// They live as long as the guide.
@MainActor enum Turntable {
  static func load() -> [CGImage] {
    let url = Brand.resources.appendingPathComponent("walkie-turn.heics")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
    return (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
  }
}

/// Where the picture of the walkie starts and which way it looks. 0 shows its left side, 1 the two
/// buttons. The body keeps clear of the column of words, 226 points plus margins.
struct Pose: Equatable {
  var left: CGFloat
  var turn: Double
  var size: CGFloat
  /// It looks towards the words, first from one side and then from the other.
  static func at(_ step: Int, microphone: Bool) -> Pose {
    switch step {
    case 1: Pose(left: 164, turn: 0.68, size: 480)
    case 2: Pose(left: -138, turn: 0.04, size: 460)
    case 3: Pose(left: 174, turn: 0.6, size: 460)
    case 4: Pose(left: -148, turn: 0.1, size: 470)
    case 5: microphone ? Pose(left: 143, turn: 1, size: 450) : Pose(left: 174, turn: 0.55, size: 470)
    default: Pose(left: -154, turn: 0.04, size: 480)
    }
  }
  var isRight: Bool { left > 0 }
}

/// Draws the frame for an angle, so animating the angle turns the walkie.
private struct Figure: View, Animatable {
  let frames: [CGImage]
  var turn: Double
  nonisolated var animatableData: Double {
    get { turn }
    set { turn = newValue }
  }
  var body: some View {
    if !frames.isEmpty {
      let index = Int((min(1, max(0, turn)) * Double(frames.count - 1)).rounded())
      Image(decorative: frames[index], scale: 1).resizable().interpolation(.high)
    }
  }
}

/// The orange stage of the guide. One walkie for every step: it slides and turns to its next place
/// while the words change sides.
struct Stage: View {
  let step: Int
  let workspace: Workspace
  let strings: Localization
  @Binding var microphone: Bool
  @State private var frames = Turntable.load()
  /// The place where the walkie has finished arriving.
  @State private var settled: Pose
  @State private var afloat = false
  @Environment(\.comfort) private var comfort
  init(step: Int, workspace: Workspace, strings: Localization, microphone: Binding<Bool>) {
    self.step = step
    self.workspace = workspace
    self.strings = strings
    _microphone = microphone
    _settled = State(initialValue: .at(step, microphone: microphone.wrappedValue))
  }
  private var lessons: Lessons { Lessons(workspace, microphone: microphone) }
  private var pose: Pose { .at(step, microphone: microphone) }

  var body: some View {
    let pose = pose
    Color.clear.frame(maxWidth: .infinity, minHeight: 90, maxHeight: .infinity)
      .overlay(alignment: .topLeading) { walkie(pose) }
      .overlay(alignment: pose.isRight ? .leading : .trailing) {
        // Inside a stack of its own, or the overlay would fade both texts together.
        ZStack {
          words.frame(width: 226, alignment: .leading).frame(maxHeight: .infinity)
            .padding(pose.isRight ? .leading : .trailing, 20).padding(.vertical, 16)
            .id(step)
            .transition(.turn(comfort.still ? 0 : pose.isRight ? -28 : 28))
        }
      }
      .clipShape(Corner(Radius.inset)).skin(.hero, Corner(Radius.inset))
      .task(id: pose) {
        guard settled != pose else { return }
        try? await Task.sleep(for: .seconds(comfort.still ? 0 : 0.6))
        if !Task.isCancelled { withAnimation(.easeOut(duration: Time.show)) { settled = pose } }
      }
      .onAppear { afloat = !comfort.still }
  }

  private func walkie(_ pose: Pose) -> some View {
    Figure(frames: frames, turn: pose.turn)
      .frame(width: pose.size, height: pose.size)
      .overlay(alignment: .topLeading) {
        if step == 5, microphone, settled == pose, lessons.current != nil {
          ring(pose.size).transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
      }
      .shadow(color: Tint.walkieShadow.color, radius: 14, x: pose.isRight ? -8 : 12, y: 16)
      .offset(y: afloat ? 3 : -3)
      .animation(comfort.still ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: afloat)
      // The tip of the antenna stays outside.
      .offset(x: pose.left, y: -pose.size * 0.11)
      .accessibilityHidden(true)
  }
  /// One ring that moves from button to button. Positions are fractions of the last frame.
  private func ring(_ size: CGFloat) -> some View {
    let link = lessons.usesLink
    let place = link
      ? CGRect(x: 0.691, y: 0.741, width: 0.097, height: 0.144) : CGRect(x: 0.692, y: 0.550, width: 0.097, height: 0.187)
    return Halo(shape: Capsule(), still: comfort.still)
      .frame(width: place.width * size, height: place.height * size)
      .offset(x: (place.minX - place.width / 2) * size, y: (place.minY - place.height / 2) * size)
      .animation(comfort.still ? nil : .spring(duration: 0.4, bounce: 0.2), value: link)
  }

  @ViewBuilder private var words: some View {
    VStack(alignment: .leading, spacing: 14) {
      if step == 5, Lessons.linked(workspace) {
        Segments(
          label: strings.text("lesson.with"),
          options: [(true, strings.text("dji")), (false, strings.text("lesson.keyboard"))], selection: microphone
        ) { choice in
          withAnimation(comfort.still ? nil : .guide) { microphone = choice }
          workspace.tried = []
        }
      }
      Spacer(minLength: 0)
      if step == 1 { Text(verbatim: "Talkie").type(.wordmark) }
      Text(strings.text(step == 5 ? lessons.instruction : "guide.title.\(step)")).type(.headline)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(step == 5 ? [.isHeader, .updatesFrequently] : .isHeader)
      if step == 4 || step == 5 { live }
      Spacer(minLength: 0)
    }
    .foregroundStyle(Tint.glass.color)
  }
  /// The key to press, and the pill as soon as it has something to say.
  @ViewBuilder private var live: some View {
    ZStack(alignment: .leading) {
      if let state = PillState(workspace), !state.resting {
        PillView(state: state, workspace: workspace, strings: strings)
          .skin(Finish.pillBody.halo, Corner(Radius.pill), floats: true)
          .foregroundStyle(Tint.ink.color)
          .scaleEffect(0.72, anchor: .leading).frame(width: 226, alignment: .leading)
      } else if step == 4 || !microphone {
        key(strings.text("key.name"))
      }
    }
    .frame(height: 66)
    if step == 5, !microphone, lessons.current == .cancel, lessons.talking { key("esc") }
  }
  private func key(_ text: String) -> some View {
    Text(text).type(.bodyStrong.sized(17, line: 22)).foregroundStyle(Tint.ink.color).fixedSize()
      .padding(.horizontal, 20).frame(minWidth: 62, minHeight: 54)
      .skin(workspace.held ? .keyCapDown : .keyCap, Corner(Radius.control), control: true)
      .overlay {
        if step == 4 ? workspace.practice == nil : lessons.current != nil {
          Halo(shape: Corner(Radius.control + 5), still: comfort.still).padding(-5)
        }
      }
      .padding(5).accessibilityHidden(true)
  }
}
extension AnyTransition {
  /// The old words leave at once and the new ones wait for the walkie to pass, so they never overlap.
  static func turn(_ distance: CGFloat = 0) -> AnyTransition {
    .asymmetric(
      insertion: .opacity.combined(with: .offset(x: distance)).animation(.easeOut(duration: 0.32).delay(0.26)),
      removal: .opacity.animation(.easeOut(duration: 0.1)))
  }
}
extension Animation {
  /// The walkie is heavy: it gets there quickly and settles softly.
  static let guide = Animation.spring(duration: 0.75, bounce: 0.16)
}
