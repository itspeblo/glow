// Simulate global event delivery, independent display samples, and button releases.
// No access to the real pointer or the event system.
import AppKit

@main
enum Tracking {
  static func main() {
    for pair: (NSEvent.EventType, NSEvent.EventType, NSEvent.EventType) in [
      (.leftMouseDown, .leftMouseDragged, .leftMouseUp),
      (.rightMouseDown, .rightMouseDragged, .rightMouseUp),
    ] {
      let (press, drag, release) = pair
      var stream = PointerStream()
      func p(_ x: Double) -> CGPoint { CGPoint(x: x, y: 32) }
      func input(
        _ type: NSEvent.EventType, _ x: Double, _ now: Double, lag: Double = 0, down: Double? = nil,
        pid: Int64 = 0
      ) {
        stream.receive(
          type, point: p(x), source: pid, device: pid == 0, sky: pid == 42,
          origin: down.map { p($0) }, now: now, eventTime: now - lag)
      }
      func head(_ t: Double) -> CGPoint? {
        let lights = stream.trace.frame(at: t, tint: .aurora)
        if let light = lights.first {
          guard case .strand(let line, _) = light.shape else { fatalError("Circle on drag") }
          precondition(line.first == light.center && lights.count == 1)
        }
        return lights.first?.center
      }
      input(press, 100, 0)
      precondition(!stream.shouldSample(at: 0) && head(0) == nil)
      input(drag, 113, 0.01, down: 100)
      stream.sample(p(120), at: 0.016)
      precondition(head(0.016) == p(120))
      stream.sample(p(136), at: 0.024)
      input(drag, 117, 0.025, lag: 0.013)
      precondition(head(0.026) == p(136))
      stream.sample(p(150), at: 0.032)
      precondition(head(0.032) == p(150))
      precondition(head(0.080) == p(150))
      precondition(!stream.shouldSample(at: 0.21) && head(0.21) == p(150))
      input(release, 155, 0.22)
      stream.sample(p(120), at: 0.228)
      precondition(head(0.228) == p(155) && head(0.31) == p(155))
      input(drag, 132, 0.24, lag: 0.20)
      precondition(head(0.32) == p(155))
      precondition(head(1.1) == nil)
      stream.idle()
      input(press, 56, 1.2)
      input(drag, 76, 2, down: 56)
      stream.sample(p(90), at: 2.01)
      precondition(head(2.01) == p(90))
      precondition(head(2.8) == nil)
      stream.idle()
      input(drag, 92, 3)
      precondition(head(3) == p(92))
      input(release, 94, 3.01)
      precondition(head(3.01) == p(94))
      input(.mouseMoved, 222, 3.02, pid: 42)
      stream.sample(p(240), at: 3.03)
      precondition(!stream.shouldSample(at: 3.03) && head(3.03) == p(222))
      input(.mouseMoved, 34, 3.04)
      precondition(head(3.04) == nil)
      stream.sample(p(32), at: 3.05)
      precondition(head(3.05) == p(32))
    }
    print(
      "PASS late events, timeout, release endpoint, long holds, source changes, left/right drags")
    for rate in [60, 90, 120, 144] {
      var stream = PointerStream()
      var previous = CGPoint.zero
      for i in 0...rate * 3 {
        let t = Double(i) / Double(rate)
        let actual = CGPoint(x: 215 * sin(4 * t), y: 75 * sin(8 * t))
        if i % 5 == 0 {
          stream.receive(
            .leftMouseDragged, point: previous, source: 0, device: true, sky: false,
            origin: nil, now: t, eventTime: t - 0.016)
        }
        stream.sample(actual, at: t)
        let lights = stream.trace.frame(at: t, tint: .aurora)
        if i > 0 { precondition(lights.count == 1 && lights[0].center == actual) }
        previous = actual
      }
      print("PASS", rate * 3, "hardware sample frames @", rate, "Hz with one event per five frames")
    }
  }
}
