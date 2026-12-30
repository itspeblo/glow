import CoreGraphics
// Model-only replay: the same path, pauses and final adjustments for each build.
import Foundation

@main
enum DragTest {
  struct State {
    var length = 0.0, alpha = 0.0, width = 0.0
    init(_ lights: [Light]) {
      guard let l = lights.first, case .strand(let points, let energy) = l.shape else { return }
      for i in 1..<points.count {
        length += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
      }
      alpha = energy * l.opacity
      width = l.widthFactor
    }
  }
  static func main() {
    let strict = !CommandLine.arguments.contains("--report")
    for hz in [60, 120, 144] {
      var spike = 0.0
      var flash = 0.0
      var fold = 0.0
      for ms in [50, 90, 140, 180, 200, 220, 226, 245, 258, 280, 350, 460] {
        var model = Trace()
        var time = 0.0
        var x = 100.0
        func drag(_ t: Double, _ pos: Double) {
          model.move(CGPoint(x: pos, y: 100), at: t)
        }
        func frame(_ t: Double) -> State {
          State(model.frame(at: t, tint: .aurora))
        }
        let dt = 1.0 / Double(hz)
        for i in 0...hz {
          time = dt * Double(i)
          x = 100 + 1000 * time
          drag(time, x)
          _ = frame(time)
        }
        let then = time + Double(ms) / 1000
        var last = frame(time)
        for tick in 1...Int(Double(hz) * Double(ms) / 1000) {
          let hold = frame(time + Double(tick) * dt)
          if strict {
            precondition(hold.length <= last.length + 0.10 && hold.alpha <= last.alpha + 0.01)
          }
          last = hold
        }
        let previous = frame(then - 0.000001)
        drag(then, x + 1)
        let next = frame(then)
        spike = max(spike, next.length - previous.length - 1)
        flash = max(flash, next.alpha - previous.alpha)
        fold = max(fold, previous.length - next.length)
        if hz == 120 && [90, 200, 226, 258].contains(ms) {
          print(
            String(
              format: "pause %3dms + 1pt: length %.2f -> %.2f pt, opacity %.3f -> %.3f", ms,
              previous.length, next.length, previous.alpha, next.alpha))
        }
      }
      print(
        String(
          format: "%dHz resume: excess %.3fpt, collapse %.3fpt, rebound %.3f", hz, spike, fold,
          flash))
      if strict { precondition(spike < 0.2 && fold < 1.1 && flash < 0.10) }
      var jitter = Trace()
      var previous = State([])
      var worstWidth = 0.0
      var retreat = 0.0
      var prevX = 0.0
      for i in 0...(hz * 2) {
        let t = Double(i) / Double(hz)
        let x = 430 * t + 12 * sin(22 * t)
        jitter.move(CGPoint(x: x, y: 0), at: t)
        let frame = State(jitter.frame(at: t, tint: .aurora))
        if i > hz / 2 {
          worstWidth = max(worstWidth, abs(previous.width - frame.width))
          retreat = max(retreat, frame.length - previous.length - (x - prevX))
        }
        previous = frame
        prevX = x
      }
      print(
        String(
          format: "%dHz changing speed: backward travel %.3fpt/frame, width delta %.4f", hz,
          retreat, worstWidth))
      if strict { precondition(retreat < 0.2) }
    }
  }
}
