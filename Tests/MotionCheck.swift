// Offline model check, independent of thickness, textures and compositing.
// swiftc -O -parse-as-library Sources/{Light,Optics}.swift Tests/MotionCheck.swift -o .build/motion
import CoreGraphics
import Foundation

@main @MainActor
enum MotionCheck {
  private enum Route: String, CaseIterable {
    case accelerate, sparse, irregularArc, corners

    func events(hz: Int) -> [Double] {
      switch self {
      case .accelerate:
        return (0...hz).map { Double($0) / Double(hz) }
      case .sparse:
        return (0...10).map { Double($0) / 10 }
      case .corners:
        return (0...240).map { Double($0) / 240 }
      case .irregularArc:
        // Bursts, coalescing and pauses, independent of the display clock.
        let ms = [2, 5, 8, 31, 4, 11, 3, 25, 5, 6]
        var result = [0.0]
        var elapsed = 0
        for i in 0..<100 {
          elapsed += ms[i % ms.count]
          result.append(Double(elapsed) / 1000)
        }
        return result
      }
    }

    func point(_ t: Double) -> CGPoint {
      let a = 2 * Double.pi * t
      switch self {
      case .accelerate:  // 180 → 1280 → 180 pt/s
        return CGPoint(x: -900 + 730 * t - 550 * sin(a) / (2 * .pi), y: -60)
      case .sparse:
        return CGPoint(x: -270 + 200 * t, y: 40)
      case .irregularArc:
        return CGPoint(x: 136 * cos(a), y: 136 * sin(a))
      case .corners:  // 90° turn, exact 180° reversal, then retrace to origin
        let d = min(t, 1 - t) * 640
        return CGPoint(x: -200 + min(d, 160), y: -60 + max(0, d - 160))
      }
    }
  }

  private static func check(_ route: Route, hz: Int) -> Bool {
    let events = route.events(hz: hz)
    var trace = Trace()
    var next = 0
    var errors: [String: Int] = [:]
    var runs = 0
    var blanks = 0
    var previous = 0.0
    var peakDrop = 0.0
    var extents = [Double]()
    var low = CGPoint(x: Double.infinity, y: Double.infinity)
    var high = CGPoint(x: -Double.infinity, y: -Double.infinity)
    var tip = CGPoint.zero
    for i in 0...(hz * 2) {
      let t = Double(i) / Double(hz)
      func issue(_ name: String) {
        if errors[name] == nil { errors[name] = i }
      }
      while next < events.count && events[next] <= t {
        tip = route.point(events[next])
        trace.move(tip, at: events[next])
        low.x = min(low.x, tip.x)
        low.y = min(low.y, tip.y)
        high.x = max(high.x, tip.x)
        high.y = max(high.y, tip.y)
        next += 1
      }
      let lights = trace.frame(at: t, tint: .aurora)
      var strength = 0.0
      var arc = 0.0
      for light in lights {
        guard case .strand(let line, let energy) = light.shape, line.count >= 2 else {
          issue("unexpected shape")
          continue
        }
        if light.center != tip || line.first != tip { issue("head drift") }
        strength = light.opacity * energy
        if !(0...1.000001).contains(strength) { issue("invalid strength") }
        for (j, p) in line.enumerated() {
          if !p.x.isFinite || !p.y.isFinite { issue("nonfinite") }
          if route == .irregularArc {
            if !(128...136.1).contains(hypot(p.x, p.y)) { issue("cut across arc") }
          } else if p.x < low.x - 0.001 || p.x > high.x + 0.001
            || p.y < low.y - 0.001 || p.y > high.y + 0.001
          {
            issue("overshoot")
          }
          if j > 0 { arc += hypot(p.x - line[j - 1].x, p.y - line[j - 1].y) }
        }
      }
      if next >= 2 && i <= hz {
        runs += 1
        if strength < 0.05 || arc < 0.1 {
          blanks += 1
          issue("missing trail")
        }
        if runs > 1 { peakDrop = max(peakDrop, previous - strength) }
        if route == .accelerate && [hz / 4, hz / 2, hz].contains(i) { extents.append(arc) }
      } else if i > hz {
        if strength > previous + 0.001 { issue("fade brightened") }
        if previous - strength > 0.30 { issue("abrupt cutoff") }
        if i == hz * 2 && !lights.isEmpty { issue("not idle") }
      }
      previous = strength
    }
    if route == .accelerate
      && (extents.count != 3 || extents[0] >= 130 || extents[1] < 210 || extents[2] > 160)
    {
      errors["speed response"] = hz
    }
    let lengths =
      extents.isEmpty ? "" : " lengths@250/500/1000ms=\(extents.map { Int($0.rounded()) })pt"
    print(
      "\(hz) Hz \(route.rawValue) blanks=\(blanks)/\(runs) peakMovingDrop="
        + String(format: "%.3f", peakDrop) + lengths)
    for name in errors.keys.sorted() { print("  FAIL \(name) first at frame \(errors[name]!)") }
    return errors.isEmpty
  }

  static func main() {
    var passed = true
    for hz in [60, 120, 144] {
      for route in Route.allCases {
        if !check(route, hz: hz) { passed = false }
      }
    }
    if !passed { exit(1) }
    print("PASS endpoint, first segment, continuity, arc, reversal bounds and release")
  }
}
