// Run in a macOS desktop session. Measure submission and callback cadence only.
// An alpha-zero panel may be culled. No mouse events, input latency or GPU timing.
import AppKit
import QuartzCore

@main @MainActor
final class Display: NSObject, NSApplicationDelegate {
  private var panel: ScreenPanel!
  private var link: CADisplayLink?
  private var trace = Trace()
  private var input = PointerStream()
  private let drag = CommandLine.arguments.contains("--drag")
  private let seconds = CommandLine.arguments.contains("--long") ? 15.0 : 3.0
  private var samples = 0
  private var warmup = 30
  private var times = [Double]()
  private var costs = [Double]()
  private var origin: Double?
  private var nominalHz = 0

  static func main() {
    let app = NSApplication.shared
    let driver = Display()
    app.delegate = driver
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(driver) { app.run() }
  }

  func applicationDidFinishLaunching(_ note: Notification) {
    guard let screen = NSScreen.screens.first else { fail("No display available.") }
    nominalHz = max(1, screen.maximumFramesPerSecond)
    panel = ScreenPanel(on: screen)
    panel.alphaValue = 0
    let clock = screen.displayLink(target: self, selector: #selector(tick(_:)))
    let hz = Float(nominalHz)
    clock.preferredFrameRateRange = CAFrameRateRange(
      minimum: min(hz, 60), maximum: hz, preferred: hz)
    link = clock
    print(
      "Screen max \(nominalHz) Hz at \(screen.backingScaleFactor)x, alpha=0, warmup=30 callbacks")
    clock.add(to: .main, forMode: .common)
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 10) {
      self.fail("Timed out waiting for display callbacks.")
    }
  }

  @objc private func tick(_ clock: CADisplayLink) {
    let now = CACurrentMediaTime()
    if let start = times.first, now - start >= seconds {
      clock.invalidate()
      report()
      panel.orderOut(nil)
      panel.close()
      NSApp.terminate(nil)
      return
    }
    if origin == nil { origin = now }
    let t = now - origin!
    let bounds = panel.viewport
    let p = CGPoint(
      x: bounds.midX + min(240, bounds.width * 0.3) * sin(5 * t + 0.6 * sin(3 * t)),
      y: bounds.midY + min(150, bounds.height * 0.3) * sin(8 * t))
    let start = CACurrentMediaTime()
    let frame: [Light]
    if drag {
      if samples.isMultiple(of: 4) {
        input.receive(
          .leftMouseDragged, point: p, source: 0, device: true, sky: false, origin: nil, now: now,
          eventTime: now - 0.008)
      }
      input.sample(p, at: now)
      frame = input.trace.frame(at: now, tint: .aurora)
      samples += 1
    } else {
      trace.move(p, at: now)
      frame = trace.frame(at: now, tint: .aurora)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    panel.render(frame)
    CATransaction.commit()
    let elapsed = CACurrentMediaTime() - start
    if warmup > 0 {
      warmup -= 1
    } else {
      times.append(now)
      costs.append(elapsed * 1000)
    }
  }

  private func report() {
    guard times.count > 1 else { fail("Too few display callbacks to measure.") }
    let intervals = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }
    let hz = 1000 * Double(intervals.count) / intervals.reduce(0, +)
    print(
      String(format: "%.0f s sample: %d callbacks, mean cadence %.2f Hz", seconds, times.count, hz))
    for (label, series) in [("Trace through commit", costs), ("Callback interval", intervals)] {
      let sorted = series.sorted()
      func p(_ q: Int) -> Double { sorted[(q * sorted.count + 99) / 100 - 1] }
      print(
        label,
        String(
          format: "p50 %.4f  p95 %.4f  p99 %.4f  max %.4f ms",
          p(50), p(95), p(99), p(100)))
    }
    let long = intervals.filter { $0 > 1500 / Double(nominalHz) }.count
    print("Intervals >1.5 nominal periods: \(long)/\(intervals.count). No presentation timing.")
  }

  private func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
  }
}
