import AppKit
import Contracts
import SwiftUI

/// The system symbols of the design, medium weight.
struct Icon: View {
  let name: String
  var size: CGFloat = 13
  init(_ name: String, size: CGFloat = 13) {
    self.name = name
    self.size = size
  }
  var body: some View {
    Image(systemName: name).font(.system(size: size, weight: .medium)).frame(width: 16, height: 16)
      .accessibilityHidden(true)
  }
}

/// There is no system symbol for Bluetooth, so this is the drawing of the design.
struct BluetoothIcon: View {
  var body: some View {
    Path { path in
      path.move(to: CGPoint(x: 5, y: 5.5))
      for (x, y) in [(11.0, 10.5), (8, 13), (8, 3), (11, 5.5), (5, 10.5)] { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
    .frame(width: 16, height: 16).accessibilityHidden(true)
  }
}

/// Focus ring: two points wide with a gap of two.
private struct Ring: ViewModifier {
  let shape: Corner
  @Environment(\.isFocused) private var focused
  func body(content: Content) -> some View {
    content.overlay {
      if focused {
        shape.inset(by: -4).stroke(Tint.focus.color, lineWidth: 2).padding(1)
      }
    }
  }
}
extension View {
  func ring(_ shape: Corner) -> some View { modifier(Ring(shape: shape)) }
}

/// Rubber keys. The main one carries the orange slot and there is one per screen.
struct Rubber: ButtonStyle {
  enum Kind { case regular, main, quiet, danger }
  var kind = Kind.regular
  var wide = false
  func makeBody(configuration: Configuration) -> some View { Key(style: self, configuration: configuration) }
  private struct Key: View {
    let style: Rubber
    let configuration: Configuration
    @Environment(\.isEnabled) private var enabled
    @Environment(\.comfort) private var comfort
    var body: some View {
      let shape = Corner(style.wide ? Radius.glass : Radius.control)
      let quiet = style.kind == .quiet
      HStack(spacing: 8) {
        if style.kind == .main {
          Color.clear.frame(width: 4, height: 17).skin(.slot, .capsule)
        }
        configuration.label
      }
      .type(.bodyStrong).lineLimit(1).fixedSize()
      .foregroundStyle(quiet ? Tint.inkSoft.color : style.kind == .danger ? Tint.danger.color : Tint.ink.color)
      .padding(.horizontal, quiet ? 8 : 14)
      .frame(maxWidth: style.wide ? .infinity : nil, minHeight: style.wide ? 44 : 32)
      .background {
        if !quiet {
          Skin(finish: configuration.isPressed ? .rubberPressed : .rubber, shape: shape, control: true)
        } else if comfort.contrast {
          shape.strokeBorder(Tint.edge.color, lineWidth: 1)
        }
      }
      .offset(y: configuration.isPressed ? 0.5 : 0)
      .opacity(enabled ? 1 : 0.42)
      .contentShape(shape)
      .ring(shape)
      .animation(comfort.still ? nil : .easeOut(duration: Time.press), value: configuration.isPressed)
    }
  }
}
extension ButtonStyle where Self == Rubber {
  static var rubber: Rubber { Rubber() }
  static var main: Rubber { Rubber(kind: .main) }
  static var quiet: Rubber { Rubber(kind: .quiet) }
  static var danger: Rubber { Rubber(kind: .danger) }
}
/// One of the two buttons on the side of a DJI Mic 3, as they look on it.
struct MicKey: View {
  let orange: Bool
  var body: some View {
    Group {
      if orange {
        Color.clear.frame(width: 5.4, height: 20).skin(.talkSlot, .capsule)
      } else {
        Image(systemName: "link").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(-45)).soft()
      }
    }
    .frame(width: 19, height: 32).skin(.talk, .capsule, control: true).accessibilityHidden(true)
  }
}
/// Copies and says so in the same place: a tick for a moment.
struct CopyButton: View {
  let strings: Localization
  var labelled = false
  let copy: () -> Void
  @State private var copied = 0
  @State private var shown = false
  var body: some View {
    Button {
      copy()
      (shown, copied) = (true, copied + 1)
    } label: {
      if labelled {
        if shown { Icon("checkmark") }
        Text(strings.text(shown ? "copied" : "copyText"))
      } else {
        Icon(shown ? "checkmark" : "square.on.square").foregroundStyle((shown ? Tint.ready : .inkSoft).color)
      }
    }
    .buttonStyle(Rubber(kind: labelled ? .regular : .quiet))
    .accessibilityLabel(strings.text(shown ? "copied" : "copyText"))
    .task(id: copied) {
      guard copied > 0, (try? await Task.sleep(for: .seconds(1.4))) != nil else { return }
      shown = false
    }
  }
}
/// A button without a key of its own: rows, sections and segments draw themselves.
struct Bare: ButtonStyle {
  let shape: Corner
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.contentShape(shape).ring(shape)
  }
}

/// A drawn key. It gets the orange outline while the real key is down.
struct KeyCap: View {
  let text: String
  var down = false
  var large = false
  var body: some View {
    Text(text).type(.bodyStrong.sized(large ? 14 : 12, line: large ? 14 : 12)).fixedSize()
      .padding(.horizontal, large ? 16 : 9).padding(.bottom, 1)
      .frame(minWidth: 28, minHeight: large ? 36 : 26)
      .skin(down ? .keyCapDown : .keyCap, Corner(Radius.key), control: true)
  }
}

struct Slider: ToggleStyle {
  @Environment(\.comfort) private var comfort
  func makeBody(configuration: Configuration) -> some View {
    let on = configuration.isOn
    Button { configuration.isOn.toggle() } label: {
      ZStack(alignment: .topLeading) {
        Capsule().fill(Tint.ink.color).frame(width: 3, height: 8).offset(x: 9, y: 8).opacity(on ? 1 : 0)
        Color.clear.frame(width: 20, height: 20)
          .skin(Finish(tile: nil, paints: (on ? Finish.knobOn : .knob).paints, shades: Finish.knob.shades), .capsule)
          .offset(x: on ? 20 : 2, y: 2)
      }
      .frame(width: 42, height: 24, alignment: .topLeading)
      .skin(.track, .capsule, control: true)
      .animation(comfort.still ? nil : .easeOut(duration: Time.swap), value: on)
    }
    .buttonStyle(Bare(shape: .capsule))
  }
}
/// A labelled switch; the visible label is the name of its row.
struct Switch: View {
  let label: String
  let on: Bool
  let change: @MainActor (Bool) -> Void
  var body: some View {
    Toggle(label, isOn: Binding(get: { on }, set: { change($0) })).toggleStyle(Slider())
      .accessibilityLabel(label).accessibilityValue(on ? "1" : "0").accessibilityAddTraits(.isToggle)
  }
}

struct Segments<Value: Hashable>: View {
  let label: String
  let options: [(Value, String)]
  let selection: Value
  let choose: (Value) -> Void
  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.0) { value, title in
        let on = value == selection
        Button { choose(value) } label: {
          Text(title).type(.bodyStrong.sized(12, line: 16)).fixedSize()
            .foregroundStyle(on ? Tint.ink.color : Tint.inkSoft.color)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background { if on { Skin(finish: .segment, shape: Corner(Radius.key)) } }
        }
        .buttonStyle(Bare(shape: Corner(Radius.key)))
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
    .padding(3).skin(.segments, Corner(Radius.control), control: true)
    .accessibilityElement(children: .contain).accessibilityLabel(label)
  }
}

/// A menu set into the plate like a small screen. It opens the native menu.
struct Select<Value: Hashable>: View {
  let label: String
  let options: [(Value, String)]
  let selection: Value?
  var placeholder = ""
  var width: CGFloat?
  let choose: (Value) -> Void
  @State private var anchor = MenuAnchor()
  private var title: String { options.first { $0.0 == selection }?.1 ?? placeholder }
  var body: some View {
    Button { anchor.open(options.map(\.1), selected: options.firstIndex { $0.0 == selection }) {
      choose(options[$0].0)
    } } label: {
      HStack(spacing: 12) {
        Text(title).type(.body).lineLimit(1).truncationMode(.middle)
        if width != nil { Spacer(minLength: 0) }
        Icon("chevron.down", size: 9).offset(y: -2)
      }
      .padding(.horizontal, 11).frame(width: width, height: 32)
      .fixedSize(horizontal: width == nil, vertical: true)
      .skin(.field, Corner(Radius.control), control: true)
      .background { MenuAnchor.Place(anchor: anchor) }
    }
    .buttonStyle(Bare(shape: Corner(Radius.control)))
    .accessibilityLabel(label).accessibilityValue(title).accessibilityAddTraits(.isButton)
  }
}
@MainActor final class MenuAnchor: NSObject {
  fileprivate weak var view: NSView?
  private var choose: ((Int) -> Void)?
  struct Place: NSViewRepresentable {
    let anchor: MenuAnchor
    func makeNSView(context: NSViewRepresentableContext<Place>) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Place>) { anchor.view = view }
  }
  func open(_ titles: [String], selected: Int?, choose: @escaping (Int) -> Void) {
    guard let view else { return }
    self.choose = choose
    let menu = NSMenu()
    menu.appearance = NSAppearance(named: .darkAqua)
    for (i, title) in titles.enumerated() {
      let item = menu.addItem(withTitle: title, action: #selector(pick), keyEquivalent: "")
      item.target = self
      item.tag = i
      item.state = i == selected ? .on : .off
    }
    menu.minimumWidth = view.bounds.width
    menu.popUp(
      positioning: selected.flatMap { menu.item(at: $0) },
      at: NSPoint(x: 0, y: view.isFlipped ? 6 : view.bounds.height - 6), in: view)
  }
  @objc private func pick(_ item: NSMenuItem) { choose?(item.tag) }
}

struct Field: View {
  let label: String
  @Binding var text: String
  var width: CGFloat? = 190
  var submit: () -> Void = {}
  @FocusState private var focused: Bool
  var body: some View {
    TextField(label, text: $text, prompt: Text(label).foregroundStyle(Tint.inkSoft.color))
      .textFieldStyle(.plain).type(.body).focused($focused).onSubmit(submit)
      .padding(.horizontal, 11).frame(width: width, height: 32)
      .frame(maxWidth: width == nil ? .infinity : nil)
      .skin(.field, Corner(Radius.control), control: true)
      .overlay {
        if focused {
          Corner(Radius.control).inset(by: -4).stroke(Tint.focus.color, lineWidth: 2).padding(1)
        }
      }
      .accessibilityLabel(label)
  }
}

/// A row at least 48 points tall, counting the groove above it.
private struct Slot: Layout {
  let groove: CGFloat
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let size = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
    return CGSize(width: proposal.width ?? size.width, height: max(48, size.height + groove))
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(
      at: CGPoint(x: bounds.minX, y: bounds.midY + groove / 2), anchor: .leading,
      proposal: ProposedViewSize(width: bounds.width, height: nil))
  }
}
/// Rows in a plate, split by a groove and the light line under it.
struct Listing<Content: View>: View {
  var radius = Radius.glass
  @ViewBuilder let content: Content
  var body: some View {
    VStack(spacing: 0) {
      Group(subviews: content) { rows in
        ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
          Slot(groove: i == 0 ? 0 : 1) { row }
            .background(alignment: .top) {
              if i > 0 {
                VStack(spacing: 0) {
                  Tint.groove.color.frame(height: 1)
                  Tint.rowLight.color.frame(height: 1)
                }
                .accessibilityHidden(true)
              }
            }
        }
      }
    }
    .clipShape(Corner(radius)).skin(.listing, Corner(radius), control: true)
  }
}
/// One row: what it is on the left, one line of detail under it, and its control on the right.
struct Row<Lead: View, Trail: View>: View {
  let title: Text
  var detail: String?
  var strong = false
  var oneLine = false
  var compact = false
  @ViewBuilder let lead: Lead
  @ViewBuilder let trail: Trail
  var body: some View {
    HStack(spacing: 12) {
      lead
      VStack(alignment: .leading, spacing: 0) {
        title.type(strong ? .bodyStrong : .body).lineLimit(oneLine ? 1 : nil)
          .fixedSize(horizontal: false, vertical: true)
        if let detail {
          Text(detail).type(.caption).soft().lineLimit(oneLine ? 1 : nil)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      trail
    }
    .padding(.leading, 14).padding(.trailing, compact ? 6 : 14).padding(.vertical, compact ? 9 : 11)
  }
}
extension Row where Lead == EmptyView {
  init(_ title: String, detail: String? = nil, strong: Bool = false, @ViewBuilder trail: () -> Trail) {
    self.init(title: Text(title), detail: detail, strong: strong, lead: { EmptyView() }, trail: trail)
  }
}

/// Eighteen bars with the real volume, newest on the right. They jump instead of gliding: the host
/// sends at most twelve levels a second, and an animation between them would redraw every frame.
struct Meter: View {
  let levels: [Float]
  var width: CGFloat = 92
  var height: CGFloat = 24
  var body: some View {
    Canvas { context, size in
      // The drawing is 88 by 24 and keeps its proportions.
      let scale = min(size.width / 88, size.height / 24)
      context.translateBy(x: (size.width - 88 * scale) / 2, y: (size.height - 24 * scale) / 2)
      context.scaleBy(x: scale, y: scale)
      for (i, level) in levels.enumerated() {
        let tall = max(2.5, CGFloat(level) * 23)
        let bar = Path(
          roundedRect: CGRect(x: CGFloat(i) * 5, y: 12 - tall / 2, width: 2.5, height: tall), cornerRadius: 1.25)
        context.fill(bar, with: .color((level > 0.12 ? Tint.ink : .glassOff).color))
      }
    }
    .frame(width: width, height: height).accessibilityHidden(true)
  }
}
