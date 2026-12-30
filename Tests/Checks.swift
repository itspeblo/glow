import AppKit

@main
@MainActor
enum Checks {
  static func main() {
    var trace = Trace()
    for tick in 0...240 {
      trace.move(CGPoint(x: tick - 700, y: -25), at: Double(tick) / 1000)
    }
    let fast = trace.frame(at: 0.24, tint: .aurora)
    precondition(trace.path.count <= 192 && fast.count == 1)
    precondition(fast[0].center == CGPoint(x: -460, y: -25))
    guard case .strand(let path, _) = fast[0].shape else { fatalError("Pointer missing") }
    precondition(path.count > 2 && path.allSatisfy { $0.x >= -672.01 })
    trace.move(CGPoint(x: 500, y: 81), at: 0.25)
    precondition(trace.path.count == 1)
    for _ in 0..<40 { trace.click(CGPoint(x: 500, y: 81), at: 0.27) }
    precondition(trace.clicks.count == 1)
    precondition(trace.frame(at: 0.29, tint: .sunset).count == 1)
    precondition(trace.frame(at: 0.32, tint: .grove, reduced: true).count == 1)
    precondition(trace.frame(at: 1, tint: .aurora).isEmpty)
    var jump = Trace()
    let point = CGPoint(x: 1200, y: 410)
    jump.acquire(point, from: .zero, at: 2)
    jump.click(point, at: 2.02)
    let shot = jump.frame(at: 2.14, tint: .aurora)
    guard case .strand(let arc, let strength) = shot[0].shape else {
      fatalError("Missing arrival trail")
    }
    precondition(arc.count > 20 && strength > 0.9 && arc[0] == point)
    precondition(arc.allSatisfy { hypot($0.x - point.x, $0.y - point.y) < 194 })
    precondition(jump.frame(at: 2.56, tint: .aurora).isEmpty)
    var gate = ClickRecognizer()
    let far = CGPoint(x: 1230, y: 430)
    func kind(_ type: NSEvent.EventType, _ p: CGPoint, _ pid: Int64 = 0, ctrl: Bool = false)
      -> ClickKind?
    {
      gate.observe(type, at: p, source: pid, control: ctrl)
    }
    precondition(kind(.leftMouseDown, point) == nil && kind(.leftMouseUp, point) == .primary)
    precondition(kind(.leftMouseDown, point, 4) == nil)
    precondition(gate.dragOrigin(.leftMouseDragged, source: 4) == point)
    precondition(gate.dragOrigin(.rightMouseDragged, source: 4) == nil)
    precondition(gate.dragOrigin(.leftMouseDragged, source: 5) == nil)
    precondition(kind(.leftMouseDragged, far, 4) == nil)
    precondition(gate.dragOrigin(.leftMouseDragged, source: 4) == nil)
    precondition(kind(.leftMouseUp, point, 4) == nil)
    var fresh = Trace()
    fresh.beginDrag(from: .zero, to: CGPoint(x: 218, y: 0), at: 3)
    var extent = Double.infinity
    for tick in 0...42 {
      let lights = fresh.frame(at: 3 + Double(tick) / 120, tint: .aurora)
      guard lights.count == 1, case .strand(let points, _) = lights[0].shape
      else { fatalError("Missing first drag segment") }
      let distance = points[0].x - points.last!.x
      precondition(points[0].x == 218 && distance <= extent + 0.01)
      if tick == 0 { precondition(abs(distance - Trace.maxTrail) < 0.01) }
      extent = distance
    }
    precondition(extent < Trace.maxTrail * 0.5)
    print("PASS first drag segment, fixed endpoint and continuous shortening on stop")
    precondition(kind(.rightMouseDown, point) == nil && kind(.rightMouseUp, point) == .secondary)
    precondition(
      kind(.leftMouseDown, point, ctrl: true) == nil && kind(.leftMouseUp, point) == .secondary)
    for right in [false, true] {
      let press: NSEvent.EventType = right ? .rightMouseDown : .leftMouseDown
      let release: NSEvent.EventType = right ? .rightMouseUp : .leftMouseUp
      let drag: NSEvent.EventType = right ? .rightMouseDragged : .leftMouseDragged
      precondition(
        kind(press, point) == nil && kind(drag, far) == nil && kind(drag, point) == nil
          && kind(release, point) == nil)
      precondition(kind(press, point) == nil && kind(release, far) == nil)
      precondition(kind(press, point, 42) == nil && kind(release, point, 0) == nil)
      precondition(kind(release, point) == nil)
    }
    var secondary = Trace()
    secondary.click(point, at: 1, kind: .secondary)
    precondition(secondary.frame(at: 1.025, tint: .aurora).count == 1)
    let two = secondary.frame(at: 1.18, tint: .aurora)
    precondition(two.count == 2 && two[0].radius > two[1].radius)
    precondition(secondary.frame(at: 1.5, tint: .aurora).isEmpty)
    var dragOnly = Trace()
    dragOnly.acquire(point, from: .zero, at: 0)
    for i in 0...150 {
      let t = Double(i) / 120
      if t < 0.7 { dragOnly.move(CGPoint(x: point.x + sin(t * 9) * 96, y: 450), at: t) }
      for item in dragOnly.frame(at: t, tint: .aurora) {
        guard case .strand = item.shape else { fatalError("unexpected ring on drag") }
      }
    }
    print(
      "PASS release only, primary, secondary, Control-click, return drags, mismatched sources, no circles during motion"
    )
    var tap = Trace()
    tap.click(point, at: 1)
    var peak = 0.0
    var outer = 0.0
    for n in 0...55 {
      let pulse = tap.frame(at: 1 + Double(n) / 120, tint: .aurora)
      guard case .wave(let radius, _) = pulse.first?.shape else { fatalError("Expected ripple") }
      precondition(radius >= outer && radius <= 30.0)
      outer = radius
      peak = max(peak, pulse[0].opacity)
    }
    precondition(outer > 29.99 && peak <= 0.8 && peak >= 0.79)
    precondition(tap.frame(at: 1.461, tint: .aurora).isEmpty)
    print("PASS click wave diameter 60pt, opacity at most 80%, duration 460ms")
    precondition(jump.frame(at: 3, tint: .aurora).isEmpty)
    precondition(!Settings().skydiveOnly && !Settings().clicksOnly)
    for rate in [60, 90, 120, 144] {
      var test = Trace()
      var last = 0.0
      var previous: CGPoint?
      for i in 0..<rate * 2 {
        let now = Double(i) / Double(rate)
        if now < 0.9 {
          let point = CGPoint(x: sin(now * 7) * 119, y: cos(now * 4) * 81)
          test.move(point, at: now)
          previous = point
        }
        let scene = test.frame(at: now, tint: .aurora)
        var visible = 0.0
        if let tail = scene.last {
          precondition(tail.center == previous)
          guard case .strand(_, let energy) = tail.shape else { fatalError("Ring on move") }
          visible = tail.opacity * energy
        }
        if i == 1 {
          precondition(visible > 0.70, "First movement frame missing")
        } else if i > 1 {
          precondition(
            abs(visible - last) < 0.3, "A visible step in the trail at \(rate) Hz, t=\(now)")
        }
        last = visible
        if now > 1.8 { precondition(scene.isEmpty) }
      }
    }
    print("PASS 60/90/120/144 Hz simulation, hit alignment, continuous fade")
    precondition(Settings.isSkydive("com.openai.sky.dive"))
    precondition(Settings.isSkydive("com.openai.sky.dive.agent"))
    precondition(!Settings.isSkydive(nil) && !Settings.isSkydive("com.openai.sky.diver"))
    print(
      "PASS motion, negative origin, jump, high polling rate, burst, reduced motion, idle, source policy"
    )
    if CommandLine.arguments.contains("--logic") { return }

    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    precondition(
      NSImage(systemSymbolName: "cursorarrow.rays", accessibilityDescription: nil) != nil)
    let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let panel = ScreenPanel(on: NSScreen.screens[0])
    let size = panel.frame.size
    precondition(!panel.canBecomeKey && !panel.canBecomeMain && panel.ignoresMouseEvents)
    precondition(panel.frame == NSScreen.screens[0].frame)
    precondition(!panel.isVisible && !panel.isOpaque)
    let pt = CGPoint(
      x: panel.frame.minX + size.width * 0.31, y: panel.frame.minY + size.height * 0.67)
    var sample = Trace()
    sample.click(pt, at: 0)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    panel.render(sample.frame(at: 0.10, tint: .aurora))
    CATransaction.commit()
    CATransaction.flush()
    wait(0.05)
    let canvas = panel.contentView!.layer!
    precondition(canvas.bounds.size == size, "Wrong layer size \(canvas.bounds.size)")
    precondition(canvas.sublayers?.count == 2 && panel.isVisible && panel.isOnActiveSpace)
    let ctx = CGContext(
      data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 512,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 64 - 0.31 * size.width, y: 64 - 0.67 * size.height)
    canvas.render(in: ctx)
    let pixels = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let marked = (0..<16384).filter { pixels[$0 * 4 + 3] > 100 }.count
    precondition(marked > 100 && marked < 1000, "Expected a real ring. Saw \(marked) pixels")
    precondition(pixels[(64 * 128 + 64) * 4 + 3] == 0, "Center occluded")
    precondition(
      front == NSWorkspace.shared.frontmostApplication?.processIdentifier, "Focus changed")
    if CommandLine.arguments.contains("--export") {
      let img = ctx.makeImage()!
      let rep = NSBitmapImageRep(cgImage: img)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "test-ring.png"))
    }
    var arrival = Trace()
    arrival.acquire(pt, from: CGPoint(x: pt.x - 160, y: pt.y - 12), at: 0)
    arrival.click(pt, at: 0.05)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    panel.render(arrival.frame(at: 0.14, tint: .aurora))
    CATransaction.commit()
    CATransaction.flush()
    wait(0.046)
    let sampleContext = CGContext(
      data: nil, width: 780, height: 384, bitsPerComponent: 8, bytesPerRow: 3120,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sampleContext.scaleBy(x: 3, y: 3)
    sampleContext.translateBy(x: 193 - size.width * 0.31, y: 58 - size.height * 0.67)
    canvas.render(in: sampleContext)
    let data = sampleContext.data!.assumingMemoryBound(to: UInt8.self)
    let trailPixels = (0..<(780 * 384)).filter { $0 % 780 < 345 && data[$0 * 4 + 3] > 72 }.count
    precondition(trailPixels > 250, "Live tail did not extend 78 points")
    print("PASS rendered long arrival trail, visible pixels beyond 78pt:", trailPixels)
    if CommandLine.arguments.contains("--export") {
      let tailImage = NSBitmapImageRep(cgImage: sampleContext.makeImage()!)
      try! tailImage.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "test-tail.png"))
    }
    // The layer and the preview must keep the same fresh tip opacity. Reuse
    // the geometry to exercise the texture cache when only the gain changes.
    let start = CGPoint(x: pt.x - 20, y: pt.y)
    var dim = Light(center: pt, tint: .aurora, shape: .strand([pt, start], 0.04), opacity: 1)
    panel.render([dim])
    let tail = canvas.sublayers!.first!
    let faded = tail.contents as AnyObject?
    precondition(abs(tail.opacity - 0.04) < 0.001)
    dim.tipEnergy = 0.41
    panel.render([dim])
    precondition(abs(tail.opacity - 0.41) < 0.001 && tail.contents as AnyObject? !== faded)
    let relit = tail.contents as AnyObject?
    panel.render([dim])
    precondition(tail.contents as AnyObject? === relit)
    print("PASS tip brightness, tail attenuation and texture reuse")
    panel.render([])
    precondition(!panel.isVisible)
    panel.orderOut(nil)
    panel.close()
    print(
      "PASS click-through flags, focus unchanged, visible transparent panel and \(marked) opaque ring pixels"
    )
    let overlay = Overlay()
    let down = NSEvent.mouseEvent(
      with: .leftMouseDown, location: pt, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    let move = NSEvent.mouseEvent(
      with: .mouseMoved, location: pt, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 2, clickCount: 0, pressure: 0)!
    overlay.configure(Settings(skydiveOnly: true))
    precondition(overlay.isMonitoring)
    overlay.receive(down)
    precondition(!overlay.isDrawing, "Unexpected source accepted")
    overlay.configure(Settings(skydiveOnly: false, clicksOnly: true))
    overlay.receive(move)
    precondition(!overlay.isDrawing)
    let up = NSEvent.mouseEvent(
      with: .leftMouseUp, location: pt, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 3, clickCount: 1, pressure: 0)!
    let dragged = NSEvent.mouseEvent(
      with: .leftMouseDragged, location: CGPoint(x: pt.x + 60, y: pt.y), modifierFlags: [],
      timestamp: 0, windowNumber: 0, context: nil, eventNumber: 4, clickCount: 0, pressure: 1)!
    overlay.receive(down)
    precondition(!overlay.isDrawing)
    overlay.receive(dragged)
    overlay.receive(up)
    precondition(!overlay.isDrawing)
    overlay.receive(down)
    overlay.receive(up)
    precondition(overlay.isDrawing)
    wait(0.74)
    precondition(!overlay.isDrawing, "Display link did not go idle")
    overlay.configure(Settings(active: false))
    overlay.receive(down)
    precondition(!overlay.isDrawing && !overlay.isMonitoring)
    print("PASS event monitor, filtered source, clicks-only, idle after click, pause")
  }

  static func wait(_ seconds: TimeInterval) {
    let until = Date().addingTimeInterval(seconds)
    while Date() < until { RunLoop.main.run(mode: .default, before: until) }
  }
}
