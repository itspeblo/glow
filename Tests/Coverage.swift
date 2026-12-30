// Slide a constant horizontal stroke by 1/32 pixel. Track variation in summed alpha.
import CoreGraphics
import Foundation

@main enum Coverage {
  static func main() {
    for scale in [1.0, 2.0] {
      for len in [8.0, 22, 44, 82, 163, 212] {
        var values = [Double]()
        for i in 0..<32 {
          let y = 32 + Double(i) / 32 / scale
          let p = CGPoint(x: 235, y: y)
          let ink = Light(
            center: p, tint: .aurora, shape: .strand([p, CGPoint(x: 235 - len, y: y)], 1),
            opacity: 1, widthFactor: len < 90 ? 0.6 : 1)
          let img = ink.strokeImage(in: CGRect(x: 0, y: 0, width: 256, height: 64), scale: scale)!
          let data = img.dataProvider!.data!
          let raw = CFDataGetBytePtr(data)!
          var v = 0
          for i in stride(from: 3, to: img.bytesPerRow * img.height, by: 4) { v += Int(raw[i]) }
          values.append(Double(v))
        }
        print(
          String(
            format: "%.0fx  %3.0f pt  peak-to-peak total alpha %.3f %%", scale, len,
            100 * (values.max()! - values.min()!) / values.max()!))
      }
    }
  }
}
