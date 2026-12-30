// Offline CPU reference. The 120 Hz clock drives synthetic input only.
// This does not measure WindowServer, display latency or Core Animation's GPU path.
import CoreGraphics
import Darwin
import Foundation

@main @MainActor
enum Perf {
  private struct Input {
    var point: CGPoint?
    var down = false
  }

  private static func sample(_ i: Int) -> Input {
    // Keep all composited geometry inside one transparent 320 pt square.
    switch i {
    case 0..<480:
      let t = Double(i) / 120
      let p = CGPoint(x: 160 + 94 * sin(7.2 * t), y: 160 + 72 * sin(11 * t))
      return Input(point: p, down: i % 112 == 66)
    case 480..<760:
      // Four drags. Alternate direction, pause for 22 frames after each.
      let step = (i - 480) % 70
      guard step < 48 else { return Input() }
      let x = 94 * cos(Double(step) * .pi / 47)
      let direction = ((i - 480) / 70).isMultiple(of: 2) ? 1.0 : -1.0
      return Input(point: CGPoint(x: 160 + direction * x, y: 160), down: step == 0)
    default:
      // Distant jumps followed by clicks at 100 ms intervals.
      let step = (i - 760) % 12
      guard step == 0 || step == 1 else { return Input() }
      let target = ((i - 760) / 12) % 4
      let p = CGPoint(x: target.isMultiple(of: 2) ? 69 : 251, y: target < 2 ? 95 : 225)
      return Input(point: p, down: step == 1)
    }
  }

  private static func report(_ label: String, _ times: [UInt64]) {
    let sorted = times.sorted()
    func ms(_ percentile: Int) -> Double {
      Double(sorted[(sorted.count * percentile + 99) / 100 - 1]) / 1_000_000
    }
    let stats = String(
      format: "p50 %.5f  p95 %.5f  p99 %.5f  max %.5f ms",
      ms(50), ms(95), ms(99), ms(100))
    print("\(label)  \(stats)")
  }

  static func main() {
    let ctx = CGContext(
      data: nil, width: 640, height: 640, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: 2, y: 2)
    let inputs = (0..<1000).map { sample($0) }
    var logic = [UInt64]()
    var total = [UInt64]()
    logic.reserveCapacity(inputs.count)
    total.reserveCapacity(inputs.count)
    let clock = CLOCK_THREAD_CPUTIME_ID
    for warmup in [true, false] {
      var trace = Trace()
      for (index, input) in inputs.enumerated() {
        let t = Double(index) / 120
        let start = clock_gettime_nsec_np(clock)
        if let p = input.point {
          if input.down { trace.click(p, at: t) } else { trace.move(p, at: t) }
        }
        let lights = trace.frame(at: t, tint: .aurora, reduced: false)
        let ready = clock_gettime_nsec_np(clock)
        ctx.clear(CGRect(x: 0, y: 0, width: 320, height: 320))
        for light in lights { light.draw(in: ctx) }
        ctx.flush()
        let end = clock_gettime_nsec_np(clock)
        if !warmup {
          logic.append(ready - start)
          total.append(end - start)
        }
      }
    }
    print(
      "Offline, 1000 warmup + 1000 measured frames, simulated 120 Hz, 2x bitmap, calling-thread CPU"
    )
    report("Trace only   ", logic)
    report("Trace + draw ", total)
  }
}
