import AppKit

// The menu and the exported preview drive the real renderer with a deterministic, local path.
// Neither sends mouse events nor moves the system cursor.
@MainActor
enum Preview {
  static let size = CGSize(width: 272, height: 122)
  static let period = 3.2

  private static func position(_ t: Double) -> CGPoint {
    let f = min(1, max(0, (t - 1.17) / 1.06))
    let u = 1 - f * f * (3 - 2 * f)
    return CGPoint(x: 57 + 158 * u, y: 54 + 14 * u + 21 * sin(u * 2 * .pi))
  }

  static func draw(in c: CGContext, time: Double, settings: Settings, reduced: Bool) {
    let rect = CGRect(origin: .zero, size: size)
    c.saveGState()
    c.addPath(CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil))
    c.clip()
    backdrop(c, tint: settings.tint)
    let t = reduced ? 0.16 : time.truncatingRemainder(dividingBy: period)
    let cursor = position(t)
    var trace = Trace()
    let jump = t < 1.17
    let land = jump ? 0.05 : 2.23
    if !settings.clicksOnly && !reduced {
      if jump {
        trace.acquire(cursor, from: position(2.23), at: 0)
      } else {
        let end = min(t, land)
        for k in (0...108).reversed() {
          let tt = end - Double(k) / 120
          if tt >= 1.17 { trace.move(position(tt), at: tt) }
        }
      }
    }
    if t >= land { trace.click(position(land), at: land, kind: jump ? .primary : .secondary) }
    for light in trace.frame(at: t, tint: settings.tint, reduced: reduced) { light.draw(in: c) }
    drawCursor(c, cursor)
    c.restoreGState()
  }

  private static func backdrop(_ c: CGContext, tint: Tint) {
    c.setFillColor(CGColor(srgbRed: 0.028, green: 0.041, blue: 0.088, alpha: 1))
    c.fill(CGRect(origin: .zero, size: size))
    for (p, light, r) in [
      (CGPoint(x: 267, y: 116), tint.colors[1], 182.0),
      (CGPoint(x: 2, y: -12), tint.colors[2], 145.0),
    ] {
      let g = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [light.copy(alpha: 0.23)!, light.copy(alpha: 0)!] as CFArray, locations: nil)!
      c.drawRadialGradient(
        g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }
    // Quiet, curved diffraction lines on the far edges leave the pointer field clear.
    for side in 0...1 {
      c.saveGState()
      if side == 1 {
        c.translateBy(x: size.width, y: size.height)
        c.rotate(by: .pi)
      }
      for i in 0..<22 {
        let f = CGFloat(i) / 21
        c.move(to: CGPoint(x: -5, y: 68 - 59 * f))
        c.addCurve(
          to: CGPoint(x: 175, y: -24 - 17 * f), control1: CGPoint(x: 32, y: 3 + 26 * f),
          control2: CGPoint(x: 67 + 45 * f, y: -31 + 57 * f))
        c.setStrokeColor(tint.colors[side == 0 ? 2 : 0].copy(alpha: 0.04 + f * f * 0.16)!)
        c.setLineWidth(0.4)
        c.strokePath()
      }
      c.restoreGState()
    }
  }

  private static func drawCursor(_ c: CGContext, _ point: CGPoint) {
    c.saveGState()
    c.translateBy(x: point.x, y: point.y)
    c.setShadow(
      offset: CGSize(width: 0, height: -1.2), blur: 3.5, color: CGColor(gray: 0, alpha: 0.78))
    let path = CGMutablePath()
    path.move(to: .zero)
    path.addQuadCurve(to: CGPoint(x: 1.5, y: 0.5), control: CGPoint(x: 0.04, y: 1.3))
    path.addLine(to: CGPoint(x: 14, y: -11))
    path.addQuadCurve(to: CGPoint(x: 13.5, y: -12.4), control: CGPoint(x: 15, y: -12.4))
    path.addLine(to: CGPoint(x: 8.7, y: -12.4))
    path.addLine(to: CGPoint(x: 11.6, y: -18.6))
    path.addQuadCurve(to: CGPoint(x: 11.2, y: -19.7), control: CGPoint(x: 12, y: -19.4))
    path.addLine(to: CGPoint(x: 8.7, y: -21))
    path.addQuadCurve(to: CGPoint(x: 7.5, y: -20.4), control: CGPoint(x: 7.95, y: -21.4))
    path.addLine(to: CGPoint(x: 4.55, y: -14.1))
    path.addLine(to: CGPoint(x: 1.35, y: -17.4))
    path.addQuadCurve(to: CGPoint(x: 0, y: -16.85), control: CGPoint(x: -0.2, y: -18.6))
    path.closeSubpath()
    c.addPath(path)
    c.setFillColor(CGColor(gray: 0.03, alpha: 1))
    c.setStrokeColor(CGColor(gray: 1, alpha: 1))
    c.setLineWidth(1.32)
    c.setLineJoin(.round)
    c.drawPath(using: .fillStroke)
    c.restoreGState()
  }
}

@MainActor final class PreviewView: NSView {
  var settings = Settings()
  private var link: CADisplayLink?
  private var start = 0.0
  private var reduced = false

  init() {
    super.init(
      frame: CGRect(x: 0, y: 0, width: Preview.size.width + 20, height: Preview.size.height + 12))
    setAccessibilityLabel("光迹效果预览")
  }
  required init?(coder: NSCoder) { nil }
  func play(_ options: Settings) {
    pause()
    settings = options
    reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    start = CACurrentMediaTime()
    needsDisplay = true
    guard !reduced else { return }
    let clock = displayLink(target: self, selector: #selector(refresh))
    clock.add(to: .main, forMode: .common)
    link = clock
  }
  @objc private func refresh() { needsDisplay = true }
  func pause() {
    link?.invalidate()
    link = nil
  }
  override func draw(_ dirtyRect: NSRect) {
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    c.saveGState()
    c.translateBy(x: (bounds.width - Preview.size.width) / 2, y: 5)
    Preview.draw(in: c, time: CACurrentMediaTime() - start, settings: settings, reduced: reduced)
    c.restoreGState()
  }
}
