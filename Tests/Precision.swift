import CoreGraphics
// A virtual mouse reporting integer or half-point locations along straight,
// shallow diagonals. Measure interior path error without rounding the reference.
import Foundation

@main enum Precision {
  static func main() {
    let strict = !CommandLine.arguments.contains("--report")
    for quantum in [1.0, 0.5] {
      for rate in [60, 120, 144] {
        var head = 0.0
        var samples = 0
        var gaps = 0
        var rays = 0
        var squareError = 0.0
        var wobble = 0.0
        var heading = 0.0
        for velocity in [45.0, 95, 175, 310, 550] {
          for angle in [0.16, 0.48, 0.82, 1.15] {
            let nx = cos(angle)
            let ny = sin(angle)
            var trace = Trace()
            func offset(_ a: CGPoint) -> Double { (a.y - 13) * nx - (a.x - 8) * ny }
            func snap(_ x: Double) -> Double { (x / quantum).rounded() * quantum }
            var prior: Double?
            for frame in 0...rate * 2 {
              let time = Double(frame) / Double(rate)
              let input = CGPoint(
                x: 8 + snap(velocity * time * nx), y: 13 + snap(velocity * time * ny))
              trace.move(input, at: time)
              let lights = trace.frame(at: time, tint: .aurora)
              if time < 0.7 { continue }
              guard case .strand(let points, _) = lights.first?.shape, points.count > 4 else {
                gaps += 1
                continue
              }
              head = max(head, hypot(input.x - points[0].x, input.y - points[0].y))
              for p in points.dropFirst(2).dropLast(2) {
                let error = offset(p)
                squareError += error * error
                samples += 1
              }
              let angleError = atan2(points[0].y - points[1].y, points[0].x - points[1].x) - angle
              if let prior {
                wobble += pow(angleError - prior, 2)
                rays += 1
              }
              heading += angleError * angleError
              prior = angleError
            }
          }
        }
        print(
          String(
            format:
              "%.1fpt input, %3dHz  line RMS %.4fpt  heading RMS %.3f°  frame-to-frame RMS %.3f°  max tip drift %.3fpt  missing %d",
            quantum, rate, sqrt(squareError / Double(samples)),
            sqrt(heading / Double(rays + 20)) * 180 / Double.pi,
            sqrt(wobble / Double(rays)) * 180 / Double.pi, head, gaps))
        if strict {
          precondition(head < 0.0001 && gaps == 0)
          precondition(sqrt(squareError / Double(samples)) < 0.16 * quantum)
          precondition(sqrt(wobble / Double(rays)) * 180 / Double.pi < 3.0 * quantum)
        }
      }
    }
    // Precision adjustments immediately after a fast long sweep.
    for ms in [0, 65, 110, 160, 210, 270] {
      var trace = Trace()
      var prev = 0.0
      var maxShortening = 0.0
      for k in 0...240 {
        let t = Double(k) / 120
        let wait = Double(ms) / 1000
        if t <= 1 || t >= 1 + wait {
          let x = t <= 1 ? t * 1500 : 1500 + 60 * (t - 1 - wait)
          trace.move(CGPoint(x: x, y: 0), at: t)
        }
        if case .strand(let line, _) = trace.frame(at: t, tint: .aurora).first?.shape {
          let span = line.first!.x - line.last!.x
          if t > 1 { maxShortening = max(maxShortening, prev - span) }
          prev = span
        }
      }
      if strict { precondition(maxShortening < (ms == 0 ? 4.0 : 7.0)) }
      print(
        String(
          format: "sweep then 60pt/s fine drag, %dms pause: largest contraction %.2f pt/frame", ms,
          maxShortening))
    }
  }
}
