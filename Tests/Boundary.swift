// Offline event replay. No NSApplication, screen discovery or live mouse samples.
import AppKit

@main
enum Boundary {
  static func main() {
    let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let left = main.offsetBy(dx: -main.width, dy: 0)
    let above = main.offsetBy(dx: 0, dy: main.height)
    let seam = CGPoint(x: 0, y: 32)
    let top = CGPoint(x: 12, y: main.maxY)
    for layout in [[main, left, above], [above, left, main]] {
      precondition(PointerDisplay.frame(at: seam, in: layout) == main)
      precondition(PointerDisplay.frame(at: top, in: layout) == above)
      precondition(PointerDisplay.frame(at: CGPoint(x: -0.5, y: 32), in: layout) == left)
      precondition(PointerDisplay.frame(at: CGPoint(x: -10, y: 1500), in: layout) == nil)
    }
    precondition(PointerDisplay.frame(at: top, in: [main]) == main)
    for screens in [[left, main], [main, left]] {
      precondition(PointerDisplay.frame(at: CGPoint(x: 0, y: main.maxY), in: screens) == main)
    }
    for screens in [[main, above], [above, main]] {
      precondition(
        PointerDisplay.frame(at: CGPoint(x: main.maxX, y: main.maxY), in: screens) == above)
    }
    precondition(PointerDisplay.frame(at: CGPoint(x: main.maxX, y: main.maxY), in: [main]) == main)
    for hz in [60, 120, 144, 240] {
      var stream = PointerStream()
      var transitions = 0
      var owner = left
      for i in 0...hz {
        let t = Double(i) / Double(hz)
        let p = CGPoint(x: 400 * t - 200, y: main.maxY)
        stream.receive(
          .leftMouseDragged, point: p, source: 0, device: true, sky: false,
          origin: i == 0 ? CGPoint(x: -202, y: p.y) : nil, now: t, eventTime: t)
        stream.sample(p, at: t)
        guard let current = PointerDisplay.frame(at: p, in: [left, main]) else {
          fatalError("Lost outer edge at \(p)")
        }
        if owner != current {
          transitions += 1
          owner = current
        }
        let lights = stream.trace.frame(at: t, tint: .aurora)
        precondition(lights.count == 1 && lights[0].center == p)
      }
      precondition(transitions == 1 && owner == main)
    }
    print("PASS outer edges, shared seams and one cross-screen transition at 60/120/144/240 Hz")

    for (down, drag, up) in [
      (
        NSEvent.EventType.leftMouseDown, NSEvent.EventType.leftMouseDragged,
        NSEvent.EventType.leftMouseUp
      ),
      (.rightMouseDown, .rightMouseDragged, .rightMouseUp),
    ] {
      var stream = PointerStream()
      var gesture = ClickRecognizer()
      func send(_ type: NSEvent.EventType, _ point: CGPoint, _ t: Double, pid: Int64 = 0) {
        let origin = gesture.dragOrigin(type, source: pid)
        _ = gesture.observe(type, at: point, source: pid)
        stream.receive(
          type, point: point, source: pid, device: pid == 0, sky: pid == 42,
          origin: origin, now: t, eventTime: t)
      }
      func line(_ t: Double) -> [CGPoint] {
        let lights = stream.trace.frame(at: t, tint: .aurora)
        if stream.trace.isIdle { stream.idle() }
        guard let light = lights.first else { return [] }
        guard lights.count == 1, case .strand(let points, _) = light.shape else {
          fatalError("Unexpected click effect on drag")
        }
        return points
      }
      let origin = CGPoint(x: -100, y: 20)
      let far = CGPoint(x: 200, y: 420)
      send(down, origin, 0)
      send(drag, far, 0.002)
      send(up, far, 0.005)
      let stroke = line(1.0 / 120)
      precondition(stroke.count > 1 && stroke.first == far)
      let end = stroke.last!
      precondition(abs(hypot(end.x - far.x, end.y - far.y) - Trace.maxTrail) < 0.001)
      precondition(stroke.allSatisfy { abs(($0.x - far.x) * 4 - ($0.y - far.y) * 3) < 0.001 })
      // The same jump without a matching press must stay invisible.
      send(.mouseMoved, origin, 0.02)
      precondition(line(0.02).isEmpty)
      send(down, origin, 0.03)
      send(drag, far, 0.04, pid: 42)
      precondition(line(0.04).isEmpty)

      let held = CGPoint(x: -82, y: 20)
      let release = CGPoint(x: -76, y: 20)
      for (i, destination) in [release, held, release].enumerated() {
        let t = 1 + 3 * Double(i)
        send(down, origin, t)
        send(drag, held, t + 0.01)
        precondition(line(t + 0.02).first == held)
        precondition(line(t + 1).isEmpty)
        send(up, destination, t + 1.5, pid: i == 2 ? 42 : 0)
        let tail = line(t + 1.51)
        if i == 0 {
          precondition(tail.first == release && tail.last == held)
        } else {
          precondition(tail.isEmpty)
        }
      }
      send(down, held, 12)
      send(up, release, 13)
      precondition(line(13).isEmpty)
    }
    print("PASS 5 ms long drag, ordinary warp suppression, release after idle and source isolation")
  }
}
