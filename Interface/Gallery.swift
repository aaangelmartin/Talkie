import AppKit
import Contracts
import Metal
import QuartzCore
import SwiftUI

/// Draws views without a screen, for the comparison with the design and for memory checks.
@MainActor public enum Gallery {
  /// Without `composes` the views build their layers and nothing else, as in a real window.
  static func draw(_ view: some View, comfort: Comfort? = nil, margin: CGFloat = 0, composes: Bool = true) -> NSBitmapImageRep? {
    let host = NSHostingView(rootView: Comfortable(forced: comfort) { view.padding(margin) })
    host.frame.size = host.fittingSize
    let window = NSWindow(
      contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isOpaque = false
    window.backgroundColor = .clear
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    // Let SwiftUI deliver its first updates.
    RunLoop.main.run(until: Date() + 0.05)
    let size = host.bounds.size
    CATransaction.flush()
    let image = composes ? host.layer.flatMap { render($0, size) } : nil
    window.contentView = nil
    window.close()
    return image
  }

  /// The same compositor as the screen, so masks, blurs and patterns look as they will there.
  /// `cacheDisplay` ignores them.
  private static func render(_ layer: CALayer, _ size: CGSize) -> NSBitmapImageRep? {
    let (width, height) = (Int(size.width * 2), Int(size.height * 2))
    let format = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    format.usage = [.renderTarget, .shaderRead]
    format.storageMode = .shared
    guard width > 0, height > 0, let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
      let texture = device.makeTexture(descriptor: format)
    else { return nil }
    let renderer = CARenderer(mtlTexture: texture, options: [
      kCARendererColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, kCARendererMetalCommandQueue: queue,
    ])
    let stage = CALayer()
    let parent = layer.superlayer
    stage.frame = CGRect(x: 0, y: 0, width: width, height: height)
    layer.removeFromSuperlayer()
    stage.addSublayer(layer)
    layer.setAffineTransform(CGAffineTransform(scaleX: 2, y: 2))
    layer.frame.origin = .zero
    renderer.layer = stage
    renderer.bounds = stage.frame
    CATransaction.flush()
    renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
    renderer.addUpdate(renderer.bounds)
    renderer.render()
    renderer.endFrame()
    if let buffer = queue.makeCommandBuffer() {
      buffer.commit()
      buffer.waitUntilCompleted()
    }
    parent?.addSublayer(layer)
    var bytes = [UInt8]()
    var row = [UInt8](repeating: 0, count: width * 4)
    // Metal counts rows from the bottom here.
    for y in (0..<height).reversed() {
      texture.getBytes(&row, bytesPerRow: width * 4, from: MTLRegionMake2D(0, y, width, 1), mipmapLevel: 0)
      bytes += row
    }
    guard let data = CFDataCreate(nil, bytes, bytes.count), let provider = CGDataProvider(data: data),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { return nil }
    return NSBitmapImageRep(cgImage: image)
  }
}
