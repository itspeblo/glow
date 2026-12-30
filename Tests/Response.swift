// Offline pixel measurements only. No event delivery, WindowServer or display latency.
// swiftc -O -parse-as-library Sources/{Light,Optics}.swift Tests/Response.swift -o .build/response
import CoreGraphics
import Foundation

@main @MainActor
enum Response {
  private struct Pixels {
    var peak: UInt8 = 0
    var head: UInt8 = 0
    var nearest = Double.infinity
    var description: String {
      let gap = nearest.isFinite ? String(format: "%.2fpt", nearest) : "none"
      return "alpha6=\(head)/255  peak=\(peak)/255  nearest=\(gap)"
    }
  }

  // Straight paths run along the exact horizontal center. Measure Euclidean distances
  // from the input coordinate to pixel centers. RGBA8 alpha >= 51 means >= 0.20.
  private static let ctx: CGContext = {
    let c = CGContext(
      data: nil, width: 704, height: 176, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    )!
    c.scaleBy(x: 2, y: 2)
    return c
  }()

  private static func measure(_ lights: [Light], tip: CGPoint) -> Pixels {
    ctx.clear(CGRect(x: 0, y: 0, width: 352, height: 88))
    for light in lights { light.draw(in: ctx) }
    ctx.flush()
    let bytes = ctx.data!.assumingMemoryBound(to: UInt8.self)
    var result = Pixels()
    for row in 0..<ctx.height {
      let base = bytes + row * ctx.bytesPerRow
      let dy = (Double(row) + 0.5) / 2 - tip.y
      for col in 0..<ctx.width {
        let a = base[4 * col + 3]
        if a == 0 { continue }
        result.peak = max(result.peak, a)
        let dx = (Double(col) + 0.5) / 2 - tip.x
        let d = hypot(dx, dy)
        if d <= 6 { result.head = max(result.head, a) }
        if a >= 51 { result.nearest = min(result.nearest, d) }
      }
    }
    return result
  }

  private static func frames(_ hz: Int, count: Int, every: Int = 1, x: (Double) -> Double)
    -> [Pixels]
  {
    var trace = Trace()
    var tip = CGPoint(x: 48, y: 44)
    return (0..<count).map { i in
      let t = Double(i) / Double(hz)
      if i.isMultiple(of: every) {
        tip.x = 48 + x(t)
        trace.move(tip, at: t)
      }
      return measure(trace.frame(at: t, tint: .aurora), tip: tip)
    }
  }

  static func main() {
    print("Offline 2x RGBA8. alpha6 = peak within 6pt of tip. nearest = closest alpha >= 51/255.")
    for hz in [120, 60] {
      print("\n\(hz) Hz · 1000pt/s · one sample per frame starting at frame 0")
      let line = frames(hz, count: hz / 4 + 1) { 1000 * $0 }
      func stamp(_ index: Int?) -> String {
        guard let i = index else { return "none" }
        return String(format: "#%d (%.2fms)", i, 1000 * Double(i) / Double(hz))
      }
      for i in line.indices where [1, 2, 4, 6, 10].contains(i * (120 / hz)) {
        print(stamp(i), line[i].description)
      }
      print(
        "first nonzero:", stamp(line.firstIndex { $0.peak > 0 }),
        "first clear:", stamp(line.firstIndex { $0.peak >= 51 }),
        "first clear within 6pt:", stamp(line.firstIndex { $0.head >= 51 }))

      // Exactly 100pt out and back. Total input arc 200pt, chord 0pt.
      let turn = frames(hz, count: hz / 5 + 1) { 100 - abs(100 - 1000 * $0) }
      print("return to origin at 200ms:", turn.last!.description)

      // Skip the initial single point. Count 10 complete 100ms intervals [0.1, 1.1).
      let step = hz / 10
      let slow = frames(hz, count: 11 * step, every: step) { 200 * $0 }.dropFirst(step)
      let events = slow.indices.filter { $0.isMultiple(of: step) }
      print(
        "20pt every 100ms · blank frames \(slow.filter { $0.peak == 0 }.count)/\(slow.count),",
        "frames below 0.20 \(slow.filter { $0.peak < 51 }.count)/\(slow.count),",
        "blank on event \(events.filter { slow[$0].peak == 0 }.count)/\(events.count)")
    }
  }
}
