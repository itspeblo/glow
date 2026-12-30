import CoreGraphics
import Foundation

private func unit(_ x: Double) -> Double { max(0, min(1, x)) }
private func smooth(_ x: Double) -> Double {
  let t = unit(x)
  return t * t * (3 - 2 * t)
}
private func length(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
private func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
  CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
}
struct Sample {
  let position: CGPoint
  let time: Double
}

enum ClickKind { case primary, secondary }
struct Pulse {
  let position: CGPoint
  let time: Double
  let kind: ClickKind
}

// AppKit's origin is at bottom left. All times are monotonic seconds.
struct Trace {
  private(set) var path = [Sample]()
  private(set) var clicks = [Pulse]()
  // The rear travels along the original path. A faster gesture can spend
  // only the distance the head just traveled, never re-expose old samples.
  private struct Flow {
    var reach = 0.0
    var pace = 0.0
    var energy = 1.0
    var cadence = 0.012

    var delay: Double { min(0.145, max(0.023, cadence * 1.27)) }
    func coast(for dt: Double, arrival: Bool) -> Flow {
      let hold = arrival ? 0.12 : delay
      guard dt > hold else { return self }
      let duration = arrival ? Trace.trailDuration : Trace.coastTime
      let remaining = 1 - smooth((dt - hold) / (duration - hold))
      var next = self
      next.reach *= arrival ? remaining : pow(remaining, 1.28)
      next.pace *= arrival ? 1 : pow(remaining, 1.5)
      next.energy *= arrival ? remaining : pow(remaining, 1.23)
      return next
    }

    mutating func advance(distance: Double, dt: Double, target: Double, arrival: Bool) {
      let first = reach < 0.001 || (dt >= Trace.coastTime && distance >= 3)
      self = coast(for: dt, arrival: arrival)
      // Coasting already consumed the rest interval. On resuming, only the
      // new motion contributes to the response of width and length.
      let delta = min(0.020, max(0.0001, dt), dt > delay ? distance / 950 : dt)
      let gain = 1 - exp(-delta / (target > pace ? 0.021 : 0.037))
      pace = first ? target : pace + (target - pace) * gain
      let cap = Trace.maxTrail * (0.53 + 0.47 * pace)
      // Decelerate the rear continuously. Never shorten an entire stroke on
      // the first small adjustment following a pause.
      let ceiling = cap + max(0, reach - cap) * exp(-delta / 0.031)
      reach = min(reach + distance, max(ceiling, reach - 440 * delta))
      energy = first ? 1 : 1 - (1 - energy) * exp(-distance / 18)
      let interval = min(0.135, dt)
      cadence += (interval - cadence) * min(0.32, 1 - exp(-dt / 0.054))
    }
  }

  private var flow = Flow()
  private var arrival: Double?
  static let trailDuration = 0.55, rippleDuration = 0.46
  static let maxTrail = 212.0
  static let coastTime = 0.465

  mutating func resetPath() {
    flow = Flow()
    path.removeAll(keepingCapacity: true)
    arrival = nil
  }

  mutating func move(_ position: CGPoint, at t: Double) {
    guard let last = path.last else {
      path.append(Sample(position: position, time: t))
      return
    }
    let distance = length(position, last.position)
    let gap = t - last.time
    if gap < 0 || (gap < Self.trailDuration && distance < 0.08) { return }
    if distance > 250 || gap >= Self.trailDuration || (gap > 0.225 && distance > 110) {
      resetPath()
      path.append(Sample(position: position, time: t))
      return
    }
    if path.count > 1 && t - path[path.count - 2].time < 0.0039 { path.removeLast() }
    path.append(Sample(position: position, time: t))
    if path.count > 192 { path.removeFirst(path.count - 192) }
    flow.advance(distance: distance, dt: gap, target: measuredPace, arrival: arrival != nil)
    arrival = nil
  }

  mutating func beginDrag(from origin: CGPoint, to point: CGPoint, at t: Double) {
    resetPath()
    move(origin, at: t - 0.012)
    move(point, at: t)
  }

  // A Skydive click can arrive without any intermediate movement samples. Draw only the
  // final curved sweep into its destination. This is visual geometry, never pointer input.
  mutating func acquire(_ position: CGPoint, from prior: CGPoint?, at t: Double) {
    let origin = prior ?? CGPoint(x: position.x - 177, y: position.y + 60)
    let travel = length(position, origin)
    guard travel > 24 else {
      move(position, at: t)
      return
    }
    path.removeAll(keepingCapacity: true)
    flow = Flow(reach: Self.maxTrail, pace: 1)
    arrival = t
    let span = min(189, travel)
    let dx = (origin.x - position.x) / travel
    let dy = (origin.y - position.y) / travel
    let curve = min(30, span * 0.23) * (dx >= 0 ? 1.0 : -1.0)
    for k in (1...40).reversed() {
      let u = Double(k) / 40
      let lift = curve * sin(.pi * u) * (0.78 + 0.46 * cos(.pi * u))
      let delta = span * u
      let point = CGPoint(
        x: position.x + delta * dx - lift * dy, y: position.y + delta * dy + lift * dx)
      path.append(Sample(position: point, time: t - 0.425 * u))
    }
    path.append(Sample(position: position, time: t))
  }

  mutating func click(_ position: CGPoint, at t: Double, kind: ClickKind = .primary) {
    // A double-click stays distinguishable from the secondary-button echo.
    clicks.removeAll { length(position, $0.position) < 4 }
    clicks.append(Pulse(position: position, time: t, kind: kind))
    if clicks.count > 3 { clicks.removeFirst() }
  }

  mutating func cancelPulses() { clicks.removeAll(keepingCapacity: true) }
  var isIdle: Bool { path.isEmpty && clicks.isEmpty }

  // Blend the chord directions at the knots, independently for x and y.
  // A harmonic tangent goes flat at reversals, so a tight turn stays inside
  // the sample bounds even when adjacent input events are far apart.
  private static func tangent(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGPoint {
    let left = max(1e-5, length(a, b))
    let right = max(1e-5, length(b, c))
    func component(_ x: Double, _ y: Double) -> Double {
      x * y > 0 ? 2 * x * y / (x + y) : 0
    }
    return CGPoint(
      x: component((b.x - a.x) / left, (c.x - b.x) / right),
      y: component((b.y - a.y) / left, (c.y - b.y) / right))
  }

  // Average distances, never cursor positions. Sampling in seconds makes the
  // width response independent of the pointing device's reporting rate.
  private var measuredPace: Double {
    guard let tip = path.last, path.count > 1 else { return 1 }
    var elapsed = 0.0
    var distance = 0.0
    var newer = tip
    for p in path.dropLast().reversed() {
      let dt = max(1e-6, newer.time - p.time)
      let span = min(0.048 - elapsed, dt)
      distance += length(newer.position, p.position) * span / dt
      elapsed += span
      if elapsed >= 0.048 { break }
      newer = p
    }
    let speed = distance / max(0.006, elapsed)
    return smooth((speed - 65) / 515)
  }

  // Walk over a bounded Hermite curve at fixed arc length. Only the part
  // behind the tip is smoothed. A pause lets the rear coast toward the tip.
  private func filament(at t: Double, motion: Flow) -> ([CGPoint], Double) {
    guard path.count > 1, let last = path.last else { return ([], 0) }
    let from = t - Self.trailDuration
    var limit = motion.reach
    guard limit > 0.08 else { return ([], 0) }
    let step = 3.0
    var line = [last.position]
    line.reserveCapacity(74)
    var total = 0.0
    var next = step
    var cursor = last.position
    var turns = [Int]()
    var direction: CGPoint?
    trail: for index in path.indices.dropLast().reversed() {
      let older = path[index]
      let newer = path[index + 1]
      // Leave enough time for the rear to reach this sample before it
      // expires. A fast sweep followed by a slow trim used to vanish in chunks.
      if arrival == nil {
        limit = min(limit, total + max(0, newer.time - from) * 480)
      }
      let a = newer.position
      let b = older.position
      let cut = older.time < from
      let fraction = cut ? unit((newer.time - from) / max(0.00001, newer.time - older.time)) : 1
      let size = length(a, b)
      guard size > 1e-5 else {
        if cut { break }
        continue
      }
      let chord = CGPoint(x: (b.x - a.x) / size, y: (b.y - a.y) / size)
      let left = direction ?? chord
      let right = index > 0 ? Self.tangent(a, b, path[index - 1].position) : chord
      direction = right
      let parts = max(1, Int(ceil(fraction * size / 4)))
      for n in 1...parts {
        let u = Double(n) * fraction / Double(parts)
        let h = u * (1 - u) * size
        var end = mix(a, b, u * u * (3 - 2 * u))
        end.x += h * ((1 - u) * left.x - u * right.x)
        end.y += h * ((1 - u) * left.y - u * right.y)
        let segment = length(cursor, end)
        if segment < 1e-6 { continue }
        while next <= total + segment && next < limit {
          line.append(mix(cursor, end, (next - total) / segment))
          next += step
        }
        if total + segment >= limit {
          cursor = mix(cursor, end, (limit - total) / segment)
          total = limit
          break trail
        }
        total += segment
        cursor = end
      }
      if cut { break }
      // Keep actual reversal knots fixed as the regular 3 pt lattice moves
      // past them. Otherwise the tip of a parked fold jumps every 3 points.
      if index > 0 {
        let previous = path[index - 1].position
        let span = length(b, previous)
        let dot = chord.x * (previous.x - b.x) + chord.y * (previous.y - b.y)
        if dot < -0.20 * span && total > 0.6 && turns.count < 32 {
          if line.count > 1 && length(line.last!, b) < 1.5 && turns.last != line.count - 1 {
            line.removeLast()
          }
          if length(line.last!, b) > 0.10 {
            turns.append(line.count)
            line.append(b)
          }
          next = total + step
        }
      }
    }
    if length(line.last!, cursor) > 0.08 { line.append(cursor) }
    guard line.count > 1 else { return ([], 0) }
    if line.count > 2 {
      let raw = line
      // Keep the tip and every reversal fixed. Fit short, nearly straight
      // runs to a chord so a pixel stair-step won't wag the first few points.
      var start = 0
      for stop in turns + [raw.count - 1] {
        defer { start = stop }
        guard stop > start + 1 else { continue }
        for i in (start + 1)..<stop {
          let r = min(3, i - start, stop - i)
          var mean = raw[i]
          for j in 1...r {
            mean = mix(mean, mix(raw[i - j], raw[i + j], 0.5), 2 / Double(2 * j + 1))
          }
          let error = length(mean, raw[i])
          line[i] = mix(raw[i], mean, min(1, 0.48 / max(0.001, error)))
        }
        let end = min(start + 5, stop)
        let a = raw[start]
        let b = raw[end]
        let chord = length(a, b)
        guard chord > 4 else { continue }
        var error = 0.0
        for i in (start + 1)..<end {
          let p = mix(a, b, length(a, raw[i]) / chord)
          error = max(error, length(raw[i], p))
        }
        let weight = 1 - smooth((error - 0.65) / 0.65)
        if weight > 0 {
          for i in (start + 1)..<end {
            let u = unit(length(a, raw[i]) / chord)
            line[i] = mix(line[i], mix(a, b, u), weight * (1 - smooth((u - 0.2) / 0.8)))
          }
        }
      }
    }
    return (line, (0.38 + 0.62 * smooth(total / 9)) * motion.energy)
  }

  mutating func frame(at t: Double, tint: Tint, reduced: Bool = false) -> [Light] {
    var result = [Light]()
    let life = reduced ? 0.28 : Self.rippleDuration
    clicks.removeAll { t - $0.time >= life }
    if let head = path.last, t - head.time < Self.trailDuration, !reduced {
      let motion = flow.coast(for: t - head.time, arrival: arrival != nil)
      let (points, energy) = filament(at: t, motion: motion)
      let opacity = arrival.map { 0.55 + 0.45 * smooth((t - $0) / 0.06) } ?? 1
      // Only the newly drawn tip lights up immediately on a tiny adjustment.
      // Give it the same decay as the rest of the stroke on release.
      let tip = 0.41 * motion.energy / max(0.001, flow.energy)
      if max(energy, tip) > 0.005 && points.count > 1 {
        result.append(
          Light(
            center: head.position, tint: tint, shape: .strand(points, energy), opacity: opacity,
            widthFactor: 0.60 + 0.40 * motion.pace, tipEnergy: tip)
        )
      }
    } else {
      resetPath()
    }

    for pulse in clicks {
      let u = unit((t - pulse.time) / life)
      let secondary = pulse.kind == .secondary
      if reduced {
        let opacity = 1 - smooth(u)
        result.append(
          Light(
            center: pulse.position, tint: tint, shape: .rim(16, secondary ? 1.7 : 0),
            opacity: opacity))
        if secondary {
          result.append(
            Light(center: pulse.position, tint: tint, shape: .rim(10, 0), opacity: 0.72 * opacity))
        }
      } else {
        let expansion = 1 - pow(1 - u, 3)
        let opacity = 0.80 * smooth(u / 0.12) * (1 - smooth((u - 0.12) / 0.88))
        let angle = secondary ? 2.5 - expansion : -0.36 + 1.15 * expansion
        result.append(
          Light(
            center: pulse.position, tint: tint, shape: .wave(12 + 18 * expansion, angle),
            opacity: opacity))
        if secondary && u > 0.115 {
          let v = (u - 0.115) / 0.885
          let echo = 0.73 * smooth(v / 0.14) * (1 - smooth((v - 0.14) / 0.86))
          result.append(
            Light(
              center: pulse.position, tint: tint,
              shape: .wave(7 + 13 * (1 - pow(1 - v, 2.6)), angle - 0.72), opacity: echo))
        }
      }
    }
    return result
  }
}

struct Light {
  enum Shape {
    case strand([CGPoint], Double)
    case rim(Double, Double)
    case wave(Double, Double)
  }
  let center: CGPoint
  let tint: Tint
  let shape: Shape
  let opacity: Double
  var widthFactor: Double = 1
  var tipEnergy: Double = 0

  var layerOpacity: Double {
    guard case .strand(_, let energy) = shape else { return opacity }
    return opacity * max(energy, tipEnergy)
  }
  var tailGain: Double {
    guard case .strand(_, let energy) = shape, energy < tipEnergy else { return 1 }
    return energy / tipEnergy
  }

  var texture: CGImage? {
    switch shape {
    case .rim: tint.design.lens
    case .wave: tint.design.wave
    case .strand: nil
    }
  }
  private static let strandExtent = Trace.maxTrail + 22
  var radius: Double {
    switch shape {
    case .rim(let r, _): r * 1.86
    case .wave(let r, _): r * 1.39
    case .strand: Self.strandExtent
    }
  }
  var angle: Double {
    switch shape {
    case .rim(_, let angle), .wave(_, let angle): angle
    case .strand: 0
    }
  }
  var rect: CGRect {
    if case .strand(let points, _) = shape {
      var lx = center.x
      var ly = center.y
      var rx = lx
      var ry = ly
      for p in points {
        lx = min(lx, p.x)
        ly = min(ly, p.y)
        rx = max(rx, p.x)
        ry = max(ry, p.y)
      }
      let width = ceil((rx - lx + 44) / 32) * 32
      let height = ceil((ry - ly + 44) / 32) * 32
      return CGRect(
        x: floor((lx + rx - width) / 2), y: floor((ly + ry - height) / 2), width: width,
        height: height)
    }
    return CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
  }

  func draw(in c: CGContext) {
    c.saveGState()
    c.translateBy(x: center.x, y: center.y)
    c.setAlpha(opacity)
    if let texture {
      c.rotate(by: angle)
      c.interpolationQuality = .high
      c.draw(texture, in: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
    } else if case .strand = shape {
      let box = rect
      let scale = max(1, min(4, hypot(c.ctm.a, c.ctm.b)))
      if let image = strokeImage(in: box, scale: scale) {
        c.setAlpha(layerOpacity)
        c.draw(image, in: box.offsetBy(dx: -center.x, dy: -center.y))
      }
    }
    c.restoreGState()
  }

}

// Two triangles per interval map the precomputed material onto the sampled curve.
// The output is one small premultiplied image. No whole-screen buffer, blur pass or
// per-frame gradient clipping. Overlapping folds keep the most luminous coverage.
private struct RibbonPatch {
  typealias Vertex = SIMD4<Double>  // x, y, texture length, texture width
  let pixels: UnsafeMutablePointer<UInt32>
  let stride: Int
  let height: Int
  let table: UnsafeBufferPointer<RibbonInk.Sum>
  let span: Int
  struct Column {
    var width = 1.0
    var scale: UInt32 = 0
  }
  let profile: UnsafeBufferPointer<Column>

  @inline(__always) func strip(_ a: Vertex, _ b: Vertex, _ c: Vertex) {
    var p = a
    var q = b
    var r = c
    if p.y > q.y { swap(&p, &q) }
    if q.y > r.y { swap(&q, &r) }
    if p.y > q.y { swap(&p, &q) }
    let first = max(0, Int(ceil(p.y - 0.5)))
    let end = min(height, Int(ceil(r.y - 0.5)))
    guard first < end else { return }
    let main = (r - p) / max(1e-9, r.y - p.y)
    let top = (q - p) / max(1e-9, q.y - p.y)
    let bottom = (r - q) / max(1e-9, r.y - q.y)
    for y in first..<end {
      let scan = Double(y) + 0.5
      var l = p + main * (scan - p.y)
      var h = scan < q.y ? p + top * (scan - p.y) : q + bottom * (scan - q.y)
      if l.x > h.x { swap(&l, &h) }
      let lo = max(0, Int(ceil(l.x - 0.5)))
      let hi = min(stride, Int(ceil(h.x - 0.5)))
      if hi <= lo { continue }
      let scale = 1 / max(1e-9, h.x - l.x)
      let ds = (h.z - l.z) * scale
      let dt = (h.w - l.w) * scale
      let offset = Double(lo) + 0.5 - l.x
      var s = l.z + ds * offset
      var t = l.w + dt * offset
      let row = pixels + stride * y
      for x in lo..<hi {
        let i = min(RibbonInk.along - 1, max(0, Int(s + 0.5)))
        let middle = Double(RibbonInk.across) / 2
        let v = (t - middle) * profile[i].width + middle
        let border = Int(floor(v + 0.5 - Double(span) * 0.5))
        let base = i * RibbonInk.columns
        let left = base + min(RibbonInk.across, max(0, border))
        let right = base + min(RibbonInk.across, max(0, border + span))
        let area = SIMD4<UInt32>(truncatingIfNeeded: table[right] &- table[left])
        let value = (area &* profile[i].scale &+ 32768) &>> 16
        let pixel = unsafeBitCast(SIMD4<UInt8>(truncatingIfNeeded: value), to: UInt32.self)
        if pixel > row[x] { row[x] = pixel }
        s += ds
        t += dt
      }
    }
  }
}

extension Light {
  // Triangle strip shared by live compositing and offline previews.
  // Coordinates are in points from the upper left. Texture indices are normalized.
  private func ribbonVertices(
    in box: CGRect, profile: inout [RibbonPatch.Column], thickness: inout Double, size: inout Double
  )
    -> [SIMD4<Float>]
  {
    guard case .strand(let line, _) = shape, line.count > 1 else { return [] }
    var arc = [0.0]
    arc.reserveCapacity(line.count)
    for i in 1..<line.count { arc.append(arc[i - 1] + length(line[i], line[i - 1])) }
    size = arc.last ?? 0
    guard size > 0.01 else { return [] }
    thickness = 16 * (0.44 + 0.56 * smooth((size - 6) / 78)) * widthFactor
    // Keep both edges of the strip on consistent sides when reversing.
    // Change the texture width rather than pinching the triangles themselves,
    // which would make the highlight zigzag across the diagonal of each quad.
    var strip = [SIMD4<Float>]()
    strip.reserveCapacity(line.count * 2)
    var normal = CGPoint.zero
    func pair(_ p: CGPoint, _ q: CGPoint, at i: Int, restart: Bool = false) {
      let step = length(p, q)
      var next = normal
      if step > 0.001 {
        next = CGPoint(x: (q.y - p.y) * thickness / step, y: (q.x - p.x) * thickness / step)
      }
      if next.x * normal.x + next.y * normal.y < 0 {
        next = CGPoint(x: -next.x, y: -next.y)
      }
      normal = next
      let x = line[i].x - box.minX
      let y = box.maxY - line[i].y
      let u = Float(arc[i] / size)
      let left = SIMD4(Float(x - next.x), Float(y - next.y), u, 0)
      if restart, let last = strip.last {
        // Degenerate triangles isolate the two limbs of a hairpin.
        strip.append(last)
        strip.append(left)
      }
      strip.append(left)
      strip.append(SIMD4(Float(x + next.x), Float(y + next.y), u, 1))
    }
    for i in line.indices {
      let a = line[max(0, i - 1)]
      let b = line[min(line.count - 1, i + 1)]
      if i > 0 && i < line.count - 1 {
        let m = line[i]
        let cosine =
          ((m.x - a.x) * (b.x - m.x) + (m.y - a.y) * (b.y - m.y))
          / max(0.0001, length(a, m) * length(m, b))
        if cosine < 0.55 {
          let reach = min(14, thickness * 1.45)
          let weight = smooth((0.55 - cosine) / 0.45)
          let density = Double(RibbonInk.along - 1) / size
          let start = max(0, Int((arc[i] - reach) * density))
          let end = min(RibbonInk.along - 1, Int((arc[i] + reach) * density))
          for k in start...end {
            let u = min(1, abs(Double(k) / density - arc[i]) / reach)
            let factor = 1 - weight * (1 - u) * (1 - u)
            profile[k].width = max(profile[k].width, 1 / max(0.02, factor))
          }
          if cosine < 0.1 {
            pair(a, m, at: i)
            pair(m, b, at: i, restart: true)
            continue
          }
        }
      }
      pair(a, b, at: i)
    }
    return strip
  }

  func strokeImage(in box: CGRect, scale: Double) -> CGImage? {
    guard case .strand(let line, _) = shape, line.count > 1 else { return nil }
    let width = Int(box.width * scale)
    let height = Int(box.height * scale)
    guard
      let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue),
      let raw = ctx.data
    else { return nil }
    var profile = [RibbonPatch.Column](repeating: .init(), count: RibbonInk.along)
    var size = 0.0
    var thickness = 0.0
    let strip = ribbonVertices(in: box, profile: &profile, thickness: &thickness, size: &size)
    guard !strip.isEmpty else { return nil }
    let span = min(64, max(1, Int((Double(RibbonInk.across) / (2 * thickness * scale)).rounded())))
    let reciprocal = 65536 / Double(span)
    let gain = tailGain
    for i in profile.indices {
      let distance = size * Double(i) / Double(RibbonInk.along - 1)
      let amount = gain == 1 ? 1 : 1 - (1 - gain) * smooth((distance - 1.4) / 4)
      profile[i].scale = UInt32((reciprocal * amount).rounded())
    }
    profile.withUnsafeBufferPointer { widths in
      tint.design.ribbon.integral.withUnsafeBufferPointer { table in
        let patch = RibbonPatch(
          pixels: raw.assumingMemoryBound(to: UInt32.self), stride: width, height: height,
          table: table, span: span, profile: widths)
        let factor = RibbonPatch.Vertex(
          scale, scale, Double(RibbonInk.along - 1), Double(RibbonInk.across))
        var a = RibbonPatch.Vertex.zero
        var b = a
        for i in strip.indices {
          let c = RibbonPatch.Vertex(strip[i]) * factor
          if i > 1 { patch.strip(a, b, c) }
          a = b
          b = c
        }
      }
    }
    return ctx.makeImage()
  }
}
