// Offline 120 Hz replay. Read the composited 2x RGBA8 pixels, including layer opacity.
import CoreGraphics
import Foundation

@main @MainActor
enum Reignite {
  private static let stop = CGPoint(x: 248, y: 20)
  private static let canvas: CGContext = {
    let c = CGContext(
      data: nil, width: 560, height: 80, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    )!
    c.scaleBy(x: 2, y: 2)
    return c
  }()

  private static func peaks(_ lights: [Light], at tip: CGPoint) -> (head: Int, tail: Int) {
    canvas.clear(CGRect(x: 0, y: 0, width: 280, height: 40))
    for light in lights { light.draw(in: canvas) }
    canvas.flush()
    let bytes = canvas.data!.assumingMemoryBound(to: UInt8.self)
    var head = 0
    var tail = 0
    for y in 0..<canvas.height {
      let row = bytes + y * canvas.bytesPerRow
      let dy = (Double(y) + 0.5) / 2 - tip.y
      for x in 0..<canvas.width {
        let alpha = Int(row[4 * x + 3])
        if alpha == 0 { continue }
        let dx = (Double(x) + 0.5) / 2 - tip.x
        if dx * dx + dy * dy <= 36 { head = max(head, alpha) } else { tail = max(tail, alpha) }
      }
    }
    return (head, tail)
  }

  static func main() {
    let strict = !CommandLine.arguments.contains("--report")
    print(
      "2x alpha /255. First and second input steps, old tail gain beyond 6pt, frames until alpha >= 51."
    )
    for ticks in [45, 50, 54, 55, 56, 66] {
      for quantum in [1.0, 0.5] {
        var trace = Trace()
        for k in 0...120 {
          let t = Double(k) / 120
          trace.move(CGPoint(x: stop.x + 1000 * (t - 1), y: stop.y), at: t)
          _ = trace.frame(at: t, tint: .aurora)
        }
        let resume = 1 + Double(ticks) / 120
        let before = peaks(trace.frame(at: resume - 1.0 / 120, tint: .aurora), at: stop)
        var tip = stop
        var steps = [Int]()
        var gain = 0
        var firstClear = -1
        for k in 0...120 {
          let dt = Double(k) / 120
          let t = resume + dt
          let next = CGPoint(x: stop.x + quantum * (1 + (8 * dt / quantum).rounded()), y: stop.y)
          let moved = next != tip
          if moved {
            // PointerStream retains the held point after a long pause.
            if k == 0 && (trace.path.isEmpty || t - 1 > Trace.coastTime) {
              trace.beginDrag(from: tip, to: next, at: t)
            } else {
              trace.move(next, at: t)
            }
            tip = next
          }
          let p = peaks(trace.frame(at: t, tint: .aurora), at: tip)
          if moved { steps.append(p.head) }
          if steps.count <= 2 { gain = max(gain, p.tail - before.tail) }
          if firstClear < 0 && p.head >= 51 { firstClear = k }
        }
        let end = peaks(
          trace.frame(at: resume + 1 + Trace.trailDuration + 0.01, tint: .aurora), at: tip)
        print(
          String(
            format: "%5.1fms  %.1fpt  steps %3d %3d  tail +%d  clear %d  end %d",
            Double(ticks) * 1000 / 120, quantum, steps[0], steps[1], gain, firstClear,
            max(end.head, end.tail)))
        if strict {
          precondition(steps[0] > 0 && max(steps[0], steps[1]) >= 51, "Slow drag did not relight")
          precondition(gain <= 25, "Old tail flashed on resume")
          precondition(end == (0, 0) && trace.isIdle, "Trail remained after release")
        }
      }
    }
  }
}
