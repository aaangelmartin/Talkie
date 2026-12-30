import AppKit
import Contracts

/// The walkie silhouette of the menu bar, drawn from the paths of the design on a 22 by 24 canvas.
enum StatusIcon: CaseIterable {
  case idle, recording, transcribing, attention

  @MainActor static func state(_ w: Workspace) -> StatusIcon {
    if w.capture == .recording || w.testing { return .recording }
    if w.isBusy { return .transcribing }
    return w.missing.isEmpty ? .idle : .attention
  }
  var key: String {
    switch self {
    case .idle: "ready"
    case .recording: "recording"
    case .transcribing: "pill.transcribing"
    case .attention: "attention"
    }
  }
  /// The antenna goes on its own: where it sinks into the body, a single even-odd path would cut.
  private func antenna() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 4.6, y: 9))
    path.line(to: NSPoint(x: 4.6, y: 2.3))
    path.appendArc(withCenter: NSPoint(x: 5.9, y: 2.3), radius: 1.3, startAngle: 180, endAngle: 0)
    path.line(to: NSPoint(x: 7.2, y: 9))
    path.close()
    return path
  }
  private func shape() -> NSBezierPath {
    let path = NSBezierPath()
    path.windingRule = .evenOdd
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) {
      path.append(NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r))
    }
    box(2, 6.5, 18, 16.5, 6)
    if self == .recording {
      box(5, 10, 12, 9.5, 3)
    } else {
      box(5.5, 10.3, 11, 4.9, 1.5)
      for y in [17, 19.3] { for x in [6.5, 9, 11.5, 14] { box(x, y, 1.5, 1.3) } }
    }
    if self == .transcribing {
      for x in [11, 14.5, 18] { box(x - 1.1, 1.9, 2.2, 2.2, 1.1) }
    }
    if self == .attention {
      box(16, 0, 2, 3)
      box(16, 3.8, 2, 1.4)
    }
    return path
  }
  /// `ink` is only for the comparison sheets: the menu bar decides its own colour.
  @MainActor func image(ink: Tint? = nil) -> NSImage {
    let size = NSSize(width: 20, height: 22)
    let image = NSImage(size: size, flipped: true) { rect in
      let fit = NSAffineTransform()
      let scale = min(rect.width / 22, rect.height / 24)
      fit.translateX(by: (rect.width - 22 * scale) / 2, yBy: (rect.height - 24 * scale) / 2)
      fit.scale(by: scale)
      fit.concat()
      (ink?.ns ?? NSColor.labelColor).setFill()
      self.antenna().fill()
      self.shape().fill()
      if self == .recording {
        Tint.rec.ns.setFill()
        NSBezierPath(ovalIn: NSRect(x: 8.1, y: 11.85, width: 5.8, height: 5.8)).fill()
      }
      return true
    }
    // A template cannot carry the red dot, so recording draws with the current label colour.
    image.isTemplate = self != .recording && ink == nil
    return image
  }
}
