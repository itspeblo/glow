import AppKit
import ImageIO
import UniformTypeIdentifiers

@main
@MainActor
enum RenderPreview {
  static func main() throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for index in 0..<Int(Preview.period * 60) {
      autoreleasepool {
        let scale = 3
        let w = Int(Preview.size.width) * scale
        let h = Int(Preview.size.height) * scale
        let ctx = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        Preview.draw(in: ctx, time: Double(index + 104) / 60, settings: Settings(), reduced: false)
        NSGraphicsContext.restoreGraphicsState()
        let out = dir.appendingPathComponent(String(format: "%03d.png", index))
        let dest = CGImageDestinationCreateWithURL(
          out as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(dest))
      }
    }
  }
}
