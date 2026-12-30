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
    // Always the same walkie and the same screen. Only what the screen shows changes.
    box(2, 6.5, 18, 16.5, 6)
    box(4.8, 9.4, 12.4, 10.7, 3.3)
    switch self {
    case .idle:
      for (i, height) in [2.6, 5.6, 3.8, 2].enumerated() {
        box(6.5 + CGFloat(i) * 2.5, 14.75 - height / 2, 1.5, height, 0.75)
      }
    case .recording: break  // The red dot has its own colour.
    case .transcribing:
      for x in [7.9, 11, 14.1] { box(x - 1.05, 13.7, 2.1, 2.1, 1.05) }
    case .attention:
      box(10.15, 11.65, 1.7, 3.85, 0.85)
      box(10.15, 16.15, 1.7, 1.7, 0.85)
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
        NSBezierPath(ovalIn: NSRect(x: 8, y: 11.75, width: 6, height: 6)).fill()
      }
      return true
    }
    // A template cannot carry the red dot, so recording draws with the current label colour.
    image.isTemplate = self != .recording && ink == nil
    return image
  }
}
