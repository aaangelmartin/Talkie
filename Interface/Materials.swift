import AppKit
import SwiftUI

/// A colour from the design. Only the generated file creates them.
struct Tint: Hashable, Sendable {
  let hex: UInt32
  let alpha: Double
  init(_ hex: UInt32, _ alpha: Double = 1) {
    self.hex = hex
    self.alpha = alpha
  }
  var ns: NSColor {
    func part(_ shift: UInt32) -> CGFloat { CGFloat(hex >> shift & 0xff) / 255 }
    return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: alpha)
  }
  var color: Color { Color(nsColor: ns) }
}
struct Stop: Sendable {
  enum Place: Sendable { case points(CGFloat), fraction(CGFloat) }
  let tint: Tint
  let place: Place
  init(_ tint: Tint, _ place: Place) {
    self.tint = tint
    self.place = place
  }
  static func gradient(_ stops: [Stop], length: CGFloat) -> Gradient {
    var last: CGFloat = 0
    return Gradient(stops: stops.map { stop in
      let place = switch stop.place {
      case .points(let value): length > 0 ? value / length : 0
      case .fraction(let value): value
      }
      last = min(1, max(last, place))
      return Gradient.Stop(color: stop.tint.color, location: last)
    })
  }
}
enum Paint: Sendable {
  case solid(Tint)
  /// Degrees as in CSS: 0 points up and 90 points right.
  case linear(Double, [Stop])
  case radial(width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat, [Stop])
  /// The two grip lines of the switch.
  case ridges(Tint, Tint)
}
/// A light or shadow line. Blur is twice the standard deviation, as the design tools write it.
struct Shade: Sendable {
  let x, y, blur, spread: CGFloat
  let tint: Tint
  let inset: Bool
  init(_ x: CGFloat, _ y: CGFloat, blur: CGFloat, spread: CGFloat, _ tint: Tint, inset: Bool = false) {
    (self.x, self.y, self.blur, self.spread) = (x, y, blur, spread)
    self.tint = tint
    self.inset = inset
  }
  /// Shadows this soft belong to a floating window, which draws them behind itself.
  var floats: Bool { !inset && y > 0 && blur > 0 && blur != 3 }
}
struct Finish: Sendable {
  let tile: Tile?
  let paints: [Paint]
  let shades: [Shade]
}

extension Finish {
  /// Only the shadow and the rim around the shape.
  var halo: Finish { Finish(tile: nil, paints: [], shades: shades.filter { !$0.inset }) }
}

enum Tile: Sendable {
  case grain, pebble
  /// Two images of about 3 KB, decoded once and repeated by the GPU.
  @MainActor private static var images = [Tile: Image]()
  @MainActor var image: Image {
    if let image = Self.images[self] { return image }
    let data = Data(base64Encoded: self == .grain ? Self.grainData : Self.pebbleData)!
    let bitmap = NSBitmapImageRep(data: data)!.cgImage!
    let image = Image(decorative: bitmap, scale: 1)
    Self.images[self] = image
    return image
  }
  @MainActor static func release() { images = [:] }
}

/// Rounded rectangle with continuous corners. Plates only round the corners that meet the brow.
struct Corner: InsettableShape {
  var radius: CGFloat
  var topOnly = false
  /// The sidebar only touches the left side of the window.
  var leftOnly = false
  var isCapsule = false
  private var inset: CGFloat = 0
  init(_ radius: CGFloat, topOnly: Bool = false) {
    self.radius = radius
    self.topOnly = topOnly
  }
  static let capsule: Corner = {
    var shape = Corner(0)
    shape.isCapsule = true
    return shape
  }()
  static let sidebar: Corner = {
    var shape = Corner(Radius.window)
    shape.leftOnly = true
    return shape
  }()
  func inset(by amount: CGFloat) -> Corner {
    var copy = self
    copy.inset += amount
    return copy
  }
  func path(in rect: CGRect) -> Path {
    let box = rect.insetBy(dx: inset, dy: inset)
    guard box.width > 0, box.height > 0 else { return Path() }
    if isCapsule { return Capsule(style: .circular).path(in: box) }
    let r = max(0, radius - inset)
    if leftOnly {
      return UnevenRoundedRectangle(
        topLeadingRadius: r, bottomLeadingRadius: r, style: .continuous).path(in: box)
    }
    guard topOnly else { return RoundedRectangle(cornerRadius: r, style: .continuous).path(in: box) }
    return UnevenRoundedRectangle(
      topLeadingRadius: r, topTrailingRadius: r, style: .continuous).path(in: box)
  }
}

/// What the user asked macOS for. Views read this one value so previews can force any combination.
struct Comfort: Equatable, Sendable {
  var contrast = false, opaque = false, still = false
}
// The Entry macro ships with Xcode, not with the Command Line Tools.
private struct ComfortKey: EnvironmentKey { static let defaultValue = Comfort() }
extension EnvironmentValues {
  var comfort: Comfort {
    get { self[ComfortKey.self] }
    set { self[ComfortKey.self] = newValue }
  }
}
/// Reads the system settings at the root of every window.
struct Comfortable<Content: View>: View {
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var opaque
  @Environment(\.accessibilityReduceMotion) private var still
  var forced: Comfort?
  @ViewBuilder let content: Content
  var body: some View {
    content
      .environment(\.comfort, forced ?? Comfort(contrast: contrast == .increased, opaque: opaque, still: still))
      .environment(\.colorScheme, .dark)
      .foregroundStyle(Tint.ink.color)
      .tint(Tint.focus.color)
      .focusEffectDisabled()  // Every control draws the ring of the design.
  }
}

/// Draws one material: outer lines, paint, grain and inner lines, in that order.
struct Skin: View {
  let finish: Finish
  let shape: Corner
  /// Outlines the control with `edge` when the user asks for more contrast.
  var control = false
  var floats = false
  @Environment(\.comfort) private var comfort
  var body: some View {
    GeometryReader { space in
      let size = space.size
      let box = shape.path(in: CGRect(origin: .zero, size: size))
      ZStack {
        ForEach(Array(finish.shades.enumerated().reversed()), id: \.offset) { _, shade in
          if !shade.inset, !shade.floats || floats { outer(shade, box, size) }
        }
        ForEach(Array(finish.paints.enumerated().reversed()), id: \.offset) { _, paint in
          fill(paint, size)
        }
        if let tile = finish.tile, !comfort.contrast, !comfort.opaque {
          shape.fill(ImagePaint(image: tile.image))
        }
        ForEach(Array(finish.shades.enumerated().reversed()), id: \.offset) { _, shade in
          if shade.inset { inner(shade, box, size) }
        }
        if control && comfort.contrast { shape.strokeBorder(Tint.edge.color, lineWidth: 1) }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
  @ViewBuilder private func outer(_ shade: Shade, _ box: Path, _ size: CGSize) -> some View {
    let grown = shape.inset(by: -shade.spread).path(
      in: CGRect(origin: CGPoint(x: shade.x, y: shade.y), size: size))
    if shade.blur > 0 {
      if !comfort.opaque || shade.floats {
        grown.fill(shade.tint.color).blur(radius: shade.blur / 2)
      }
    } else {
      grown.subtracting(box).fill(shade.tint.color)
    }
  }
  @ViewBuilder private func inner(_ shade: Shade, _ box: Path, _ size: CGSize) -> some View {
    let hole = shape.inset(by: shade.spread).path(
      in: CGRect(origin: CGPoint(x: shade.x, y: shade.y), size: size))
    if shade.blur > 0 {
      Path(CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20)).subtracting(hole)
        .fill(shade.tint.color).blur(radius: shade.blur / 2).clipShape(shape)
    } else {
      box.subtracting(hole).fill(shade.tint.color)
    }
  }
  @ViewBuilder private func fill(_ paint: Paint, _ size: CGSize) -> some View {
    switch paint {
    case .solid(let tint): shape.fill(tint.color)
    case .linear(let degrees, let stops):
      let angle = degrees * .pi / 180
      let (dx, dy) = (sin(angle), -cos(angle))
      let length = abs(size.width * dx) + abs(size.height * dy)
      let half = CGPoint(x: dx * length / 2 / max(1, size.width), y: dy * length / 2 / max(1, size.height))
      shape.fill(LinearGradient(
        gradient: Stop.gradient(stops, length: length),
        startPoint: UnitPoint(x: 0.5 - half.x, y: 0.5 - half.y),
        endPoint: UnitPoint(x: 0.5 + half.x, y: 0.5 + half.y)))
    case .radial(let width, let height, let x, let y, let stops):
      // Draw a circle and stretch it into the ellipse of the design.
      let radius = width * size.width
      let stretch = height * size.height / max(1, radius)
      Rectangle()
        .fill(RadialGradient(
          gradient: Stop.gradient(stops, length: radius),
          center: UnitPoint(x: x, y: 0), startRadius: 0, endRadius: radius))
        .frame(width: size.width, height: size.height / max(0.01, stretch))
        .scaleEffect(x: 1, y: stretch, anchor: .top)
        .frame(width: size.width, height: size.height, alignment: .top)
        .offset(y: y * size.height)
        .clipShape(shape)
    case .ridges(let dark, let light):
      HStack(spacing: 2) {
        ForEach(0..<2, id: \.self) { _ in
          HStack(spacing: 0) {
            dark.color.frame(width: 1)
            light.color.frame(width: 1)
          }
        }
      }
      .frame(width: 6, height: 8).offset(x: -1)
    }
  }
}
extension View {
  func skin(_ finish: Finish, _ shape: Corner, control: Bool = false, floats: Bool = false) -> some View {
    background { Skin(finish: finish, shape: shape, control: control, floats: floats) }
  }
}

/// A type style: the size, line height and tracking of the design.
struct Style: Sendable {
  let size, line, tracking: CGFloat
  let weight: Int
  let brand: Bool
  init(_ size: CGFloat, line: CGFloat, weight: Int, tracking: CGFloat, brand: Bool) {
    (self.size, self.line, self.tracking) = (size, line, tracking)
    self.weight = weight
    self.brand = brand
  }
  func sized(_ size: CGFloat, line: CGFloat, weight: Int? = nil) -> Style {
    Style(size, line: line, weight: weight ?? self.weight, tracking: tracking, brand: brand)
  }
  @MainActor var native: NSFont {
    if brand, Brand.registered, let font = NSFontManager.shared.font(
      withFamily: "Red Hat Display", traits: [], weight: 9, size: size)
      ?? NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: "Red Hat Display"]), size: size)
    { return font }
    let weights: [Int: NSFont.Weight] = [400: .regular, 500: .medium, 600: .semibold, 700: .bold, 800: .heavy]
    return .systemFont(ofSize: size, weight: weights[weight] ?? .regular)
  }
}
@MainActor enum Brand {
  /// The app bundle in use, or the design folder when views are drawn from the command line.
  static var resources = Bundle.main.resourceURL!
  /// Loaded the first time a window needs the brand type.
  static let registered: Bool = CTFontManagerRegisterFontsForURL(
    resources.appendingPathComponent("RedHatDisplay-ExtraBold.woff2") as CFURL, .process, nil)
}
/// The line SwiftUI gives a font. Its rounding matches no font metric, so ask it once per size.
@MainActor enum LineHeight {
  private static var known = [String: CGFloat]()
  static func of(_ font: NSFont) -> CGFloat {
    let key = "\(font.fontName) \(font.pointSize)"
    if let height = known[key] { return height }
    let height = NSHostingView(rootView: Text(verbatim: "A").font(Font(font))).fittingSize.height
    known[key] = height
    return height
  }
}
private struct Typed: ViewModifier {
  let style: Style
  func body(content: Content) -> some View {
    let font = style.native
    let natural = LineHeight.of(font)
    let extra = style.line - natural
    // The design splits the leading like a browser: whole points, except for a single one.
    let top = abs(extra) == 1 ? extra / 2 : floor(extra / 2)
    content.font(Font(font)).tracking(style.tracking).lineSpacing(max(0, extra))
      .padding(.top, top).padding(.bottom, extra - top)
  }
}
extension View {
  func type(_ style: Style) -> some View { modifier(Typed(style: style)) }
  func soft() -> some View { foregroundStyle(Tint.inkSoft.color) }
}

/// The two lights of the walkie.
enum Lamp: Sendable, Equatable { case off, rec, ready, link }
struct Light: View {
  let lamp: Lamp
  var body: some View {
    let finish: Finish = switch lamp {
    case .off: .light
    case .rec: .lightRec
    case .ready: .lightReady
    case .link: .lightLink
    }
    Color.clear.frame(width: 16, height: 6).skin(finish, .capsule, control: true)
  }
}

/// Four rows of elongated holes, as wide as the screen above it.
struct Grille: View {
  var body: some View {
    Canvas { context, size in
      // Whole holes only, centred, with one less in every other row like the walkie.
      let count = max(1, Int((size.width + 4) / 11))
      func row(_ y: CGFloat, _ holes: Int, _ tint: Tint) {
        var path = Path()
        let start = (size.width - CGFloat(holes * 11 - 4)) / 2
        for hole in 0..<holes {
          path.addPath(
            Capsule().path(in: CGRect(x: start + CGFloat(hole * 11), y: y, width: 7, height: 5)))
        }
        context.fill(path, with: .color(tint.color))
      }
      for top in [CGFloat(0), 13] {
        for (shift, tint) in [(CGFloat(0.9), Tint.holeLight), (0, .hole)] {
          row(top + 1 + shift, count, tint)
          row(top + 7.5 + shift, count - 1, tint)
        }
      }
    }
    .frame(height: 26).accessibilityHidden(true)
  }
}

/// Body and plate with the brow between them, cut to the outline of the window. The tiles are
/// composited first: SwiftUI does not clip a repeated image drawn straight into the window.
/// What falls outside the outline, shadow included, is the `halo`.
struct Case: View {
  let frame, plate: Finish
  let radius, cap: CGFloat
  init(body: Finish, plate: Finish, radius: CGFloat, cap: CGFloat) {
    (self.frame, self.plate) = (body, plate)
    (self.radius, self.cap) = (radius, cap)
  }
  var body: some View {
    ZStack {
      Skin(finish: Finish(tile: frame.tile, paints: frame.paints, shades: frame.shades.filter(\.inset)), shape: Corner(radius))
      Skin(finish: plate, shape: Corner(radius, topOnly: true)).padding(.top, cap)
    }
    .compositingGroup().clipShape(Corner(radius))
  }
}

/// Cap, brow and plate: every window is built from these.
struct Shell<Leading: View, Title: View, Trailing: View, Content: View>: View {
  var cap: CGFloat = 40
  @ViewBuilder let leading: Leading
  @ViewBuilder let title: Title
  @ViewBuilder let trailing: Trailing
  @ViewBuilder let content: Content
  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        HStack { leading; Spacer(); trailing }
        title.type(.bodyStrong)
      }
      .padding(.horizontal, 16).frame(height: cap)
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipShape(Corner(Radius.window))
    }
    .background { Case(body: .body, plate: .plate, radius: Radius.window, cap: cap) }
  }
}
