import AppKit
import QuartzCore

struct Settings {
  var active = true
  var skydiveOnly = false
  var clicksOnly = false
  var tint: Tint = .aurora

  static func isSkydive(_ identifier: String?) -> Bool {
    identifier == "com.openai.sky.dive" || identifier == "com.openai.sky.dive.agent"
  }
}

// Recognize clicks at release. A drag cancels the candidate even if the cursor returns
// to its starting position. No gesture state is shared across input sources or modes.
struct ClickRecognizer {
  private struct Press {
    let position: CGPoint
    let source: Int64
    let secondary: Bool
    let kind: ClickKind
  }
  private var press: Press?

  func dragOrigin(_ type: NSEvent.EventType, source: Int64) -> CGPoint? {
    guard let press, press.source == source,
      type == (press.secondary ? .rightMouseDragged : .leftMouseDragged)
    else { return nil }
    return press.position
  }
  mutating func observe(
    _ type: NSEvent.EventType, at position: CGPoint, source: Int64, control: Bool = false
  ) -> ClickKind? {
    switch type {
    case .leftMouseDown, .rightMouseDown:
      let right = type == .rightMouseDown
      press = Press(
        position: position, source: source, secondary: right,
        kind: right || control ? .secondary : .primary)
    case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .otherMouseDown:
      press = nil
    case .mouseMoved:
      if let start = press,
        source != start.source
          || hypot(position.x - start.position.x, position.y - start.position.y) > 3
      {
        press = nil
      }
    case .leftMouseUp, .rightMouseUp:
      defer { press = nil }
      guard let start = press, start.source == source, start.secondary == (type == .rightMouseUp),
        hypot(position.x - start.position.x, position.y - start.position.y) <= 3
      else { return nil }
      return start.kind
    default: break
    }
    return nil
  }
}

// Global events arrive asynchronously. For a hardware gesture, use them
// to start and delimit the stroke, then keep the display samples themselves.
// Late copies of motion events cannot rewind an already presented endpoint.
struct PointerStream {
  var trace = Trace()
  private var source: Int64?
  private var pollingUntil = -Double.infinity
  private var dragButton: NSEvent.EventType?
  private var heldPoint: CGPoint?
  private var lastSampleTime = -Double.infinity
  private var anchor: Sample?

  func shouldSample(at time: Double) -> Bool { time <= pollingUntil }

  mutating func sample(_ point: CGPoint, at time: Double) {
    guard shouldSample(at: time), time > lastSampleTime else { return }
    lastSampleTime = time
    if trace.path.last?.position != point {
      trace.move(point, at: time)
      if dragButton != nil {
        heldPoint = point
        pollingUntil = time + 0.175
      }
    }
  }

  mutating func receive(
    _ type: NSEvent.EventType, point: CGPoint, source id: Int64,
    device: Bool, sky: Bool, origin: CGPoint?, now: Double, eventTime: Double
  ) {
    let drag = type == .leftMouseDragged || type == .rightMouseDragged || type == .otherMouseDragged
    if source != id {
      trace.resetPath()
      pollingUntil = -.infinity
      dragButton = nil
      heldPoint = nil
      lastSampleTime = -.infinity
      if !sky { anchor = nil }
      source = id
    }
    guard drag || type == .mouseMoved else {
      pollingUntil = -.infinity
      // Mouse-up may be the only event at the actual destination. A simple
      // click must never add a fictitious motion segment.
      if dragButton == type {
        if let last = trace.path.last, now - last.time < Trace.coastTime {
          trace.move(point, at: now)
        } else if let heldPoint, heldPoint != point {
          // The old line can expire while the button remains down.
          trace.beginDrag(from: heldPoint, to: point, at: now)
        }
      }
      dragButton = nil
      heldPoint = nil
      lastSampleTime = eventTime
      return
    }
    let continuing = shouldSample(at: now)
    if device && eventTime < lastSampleTime && !continuing { return }
    let start = drag ? (origin ?? heldPoint) : nil
    if drag {
      trace.cancelPulses()
      dragButton =
        type == .leftMouseDragged
        ? .leftMouseUp : (type == .rightMouseDragged ? .rightMouseUp : .otherMouseUp)
    } else {
      dragButton = nil
      heldPoint = nil
    }
    pollingUntil = device ? now + (drag ? 0.175 : 0.085) : -.infinity
    if device && continuing && !trace.path.isEmpty {
      return
    }
    let t = device ? now : eventTime
    let jump =
      trace.path.last.map {
        t - $0.time > 0.20 || hypot($0.position.x - point.x, $0.position.y - point.y) > 144
      } ?? true
    let firstSpan = origin.map { hypot(point.x - $0.x, point.y - $0.y) } ?? 0
    if device, drag, let origin, firstSpan > 250 {
      // Only a confirmed press/drag pair can span a coalesced first segment.
      // Keep its visible end without weakening the warp guard for ordinary moves.
      let dx = origin.x - point.x
      let dy = origin.y - point.y
      let k = Trace.maxTrail / firstSpan
      trace.beginDrag(from: CGPoint(x: point.x + k * dx, y: point.y + k * dy), to: point, at: t)
    } else if let start, trace.path.isEmpty || t - (trace.path.last?.time ?? t) > Trace.coastTime {
      trace.beginDrag(from: start, to: point, at: t)
    } else if sky && jump && !drag {
      let previous = anchor.flatMap { t - $0.time < 6 ? $0.position : nil }
      trace.acquire(point, from: previous, at: t)
    } else {
      trace.move(point, at: t)
    }
    if drag { heldPoint = point }
    anchor = sky ? Sample(position: point, time: t) : nil
  }

  mutating func idle() {
    trace = Trace()
    pollingUntil = -.infinity
  }
}

// Prefer the normal half-open owner at a shared edge. A pointer clamped
// to the outer top or right edge can lie exactly at maxY or maxX.
enum PointerDisplay {
  static func frame(at point: CGPoint, in frames: some Collection<CGRect>) -> CGRect? {
    if let owner = frames.first(where: { $0.contains(point) }) { return owner }
    var corner: CGRect?
    for frame in frames
    where (frame.minX...frame.maxX).contains(point.x)
      && (frame.minY...frame.maxY).contains(point.y)
    {
      // A shared edge takes precedence over a single touching corner.
      if point.x < frame.maxX || point.y < frame.maxY { return frame }
      corner = frame
    }
    return corner
  }
}

@MainActor
final class ScreenPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  private let canvas = CALayer()
  private let tail = CALayer()
  private var previousPoints: [CGPoint] = []
  private var previousTint: Tint?
  private var previousWidth = 0.0
  private var previousGain = 1.0
  private var sprites = [CALayer]()
  let viewport: CGRect
  private(set) var showing = false

  init(on screen: NSScreen) {
    viewport = screen.frame
    super.init(
      contentRect: viewport, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    isOpaque = false
    backgroundColor = .clear
    ignoresMouseEvents = true
    hasShadow = false
    isMovable = false
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    animationBehavior = .none
    level = .popUpMenu
    collectionBehavior = [
      .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .transient, .ignoresCycle,
    ]
    let host = NSView(frame: CGRect(origin: .zero, size: viewport.size))
    host.layer = canvas
    host.wantsLayer = true
    canvas.masksToBounds = true
    canvas.contentsScale = screen.backingScaleFactor
    tail.contentsScale = screen.backingScaleFactor
    tail.isHidden = true
    canvas.addSublayer(tail)
    contentView = host
    setFrame(viewport, display: false)
  }

  func render(_ lights: [Light]) {
    var used = 0
    var drawTail = false
    for light in lights {
      let rect = light.rect
      guard rect.intersects(viewport) else { continue }
      let p = CGPoint(x: light.center.x - viewport.minX, y: light.center.y - viewport.minY)
      if let texture = light.texture {
        if used == sprites.count {
          let layer = CALayer()
          layer.minificationFilter = .trilinear
          sprites.append(layer)
          canvas.addSublayer(layer)
        }
        let layer = sprites[used]
        layer.isHidden = false
        if (layer.contents as AnyObject?) !== texture {
          layer.contents = texture
          layer.bounds = CGRect(x: 0, y: 0, width: texture.width, height: texture.height)
        }
        let scale = 2 * light.radius / Double(texture.width)
        layer.position = p
        layer.setAffineTransform(
          CGAffineTransform(rotationAngle: light.angle).scaledBy(x: scale, y: scale))
        layer.opacity = Float(light.opacity)
        used += 1
      } else if case .strand(let points, _) = light.shape {
        // Composite the finished material directly. During the release only opacity
        // changes until the tail starts receding, so an unchanged image is reused.
        if previousTint != light.tint || previousPoints != points
          || previousWidth != light.widthFactor || previousGain != light.tailGain
        {
          tail.contents = light.strokeImage(in: rect, scale: tail.contentsScale)
          tail.position = CGPoint(x: rect.midX - viewport.minX, y: rect.midY - viewport.minY)
          tail.bounds = CGRect(origin: .zero, size: rect.size)
          previousPoints = points
          previousTint = light.tint
          previousWidth = light.widthFactor
          previousGain = light.tailGain
        }
        tail.opacity = Float(light.layerOpacity)
        drawTail = true
      }
    }
    for i in used..<sprites.count { sprites[i].isHidden = true }
    tail.isHidden = !drawTail
    if !drawTail && !previousPoints.isEmpty {
      previousPoints = []
      tail.contents = nil
    }
    let shouldShow = used > 0 || drawTail
    if shouldShow != showing {
      showing = shouldShow
      if showing { orderFrontRegardless() } else { orderOut(nil) }
    }
  }
}

@MainActor
final class Overlay: NSObject {
  private var panels: [ScreenPanel] = []
  private var observation: Any?
  private var clock: CADisplayLink?
  private var clockFrame = CGRect.null
  private var lastSource: NSRunningApplication?
  private var stream = PointerStream()
  private var gesture = ClickRecognizer()
  private(set) var settings = Settings()
  private var reduced = false
  var isMonitoring: Bool { observation != nil }
  var isDrawing: Bool { clock?.isPaused == false }

  func configure(_ options: Settings) {
    stop()
    settings = options
    guard options.active else { return }
    reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    _ = options.tint.design  // Precompute outside the event callback.
    panels = NSScreen.screens.map { ScreenPanel(on: $0) }
    let mask: NSEvent.EventTypeMask = [
      .leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp,
      .otherMouseDown, .otherMouseUp, .mouseMoved, .leftMouseDragged, .rightMouseDragged,
      .otherMouseDragged,
    ]
    observation = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
      MainActor.assumeIsolated { self?.receive(event) }
    }
  }

  private func clear() {
    clock?.isPaused = true
    stream.idle()
    render([])
  }

  func stop() {
    if let observation { NSEvent.removeMonitor(observation) }
    observation = nil
    clear()
    clock?.invalidate()
    clock = nil
    panels.forEach { $0.close() }
    panels.removeAll()
    gesture = ClickRecognizer()
    lastSource = nil
    stream = PointerStream()
  }

  private func fromSkydive(_ raw: Int64) -> Bool {
    guard
      let pid = pid_t(exactly: raw), pid > 0
    else { return false }
    if lastSource?.processIdentifier != pid || lastSource?.isTerminated != false {
      lastSource = NSRunningApplication(processIdentifier: pid)
    }
    return Settings.isSkydive(lastSource?.bundleIdentifier)
  }

  func receive(_ event: NSEvent) {
    guard isMonitoring else { return }
    let cg = event.cgEvent
    let source = cg?.getIntegerValueField(.eventSourceUnixProcessID) ?? -1
    let sky = source > 0 && fromSkydive(source)
    if settings.skydiveOnly && !sky {
      stream = PointerStream()
      gesture = ClickRecognizer()
      if isDrawing { clear() }
      return
    }
    let point =
      event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    let now = CACurrentMediaTime()
    // Keep timestamps monotonic through a coalesced batch. Don't switch clock domains
    // for individual events when the main queue is briefly busy.
    let supplied = event.timestamp
    let t = supplied > 0 && abs(now - supplied) < 1 ? min(supplied, now) : now
    let dragOrigin = gesture.dragOrigin(event.type, source: source)
    let click = gesture.observe(
      event.type, at: point, source: source, control: event.modifierFlags.contains(.control))
    if !settings.clicksOnly && !reduced {
      let physical =
        !settings.skydiveOnly && source == 0
        && cg?.getIntegerValueField(.eventSourceStateID)
          == Int64(CGEventSourceStateID.hidSystemState.rawValue)
      stream.receive(
        event.type, point: point, source: source, device: physical, sky: sky,
        origin: dragOrigin, now: now, eventTime: t)
    }
    if let click { stream.trace.click(point, at: now, kind: click) }
    guard !stream.trace.isIdle else {
      if isDrawing { clear() }
      return
    }
    let starting = !isDrawing
    // During physical movement only the latest display sample selects the screen.
    // An asynchronously delivered event may still belong to the previous one.
    if starting || !stream.shouldSample(at: now) { selectClock(at: point) }
    if starting {
      clock?.isPaused = false
      draw(at: CACurrentMediaTime())
    } else if !panels.contains(where: { $0.showing })
      && (click != nil || stream.trace.path.count >= 2 || stream.shouldSample(at: now))
    {
      // Submit the first line as soon as there are two distinct samples.
      draw(at: now)
    }
  }

  private func selectClock(at point: CGPoint) {
    if clock != nil && clockFrame.contains(point) { return }
    let target = PointerDisplay.frame(at: point, in: panels.lazy.map(\.viewport))
    if clock != nil && (target == nil || target == clockFrame) { return }
    guard let screen = NSScreen.screens.first(where: { $0.frame == target }) ?? NSScreen.main
    else { return }
    clock?.invalidate()
    let link = screen.displayLink(target: self, selector: #selector(paint(_:)))
    clockFrame = screen.frame
    let hz = Float(max(1, screen.maximumFramesPerSecond))
    link.preferredFrameRateRange = CAFrameRateRange(
      minimum: min(hz, 60), maximum: hz, preferred: hz)
    clock = link
    link.add(to: .main, forMode: .common)
  }

  @objc private func paint(_ link: CADisplayLink) {
    guard link === clock && !link.isPaused else { return }
    draw(at: CACurrentMediaTime())
  }

  private func draw(at time: Double) {
    if stream.shouldSample(at: time) {
      let position = NSEvent.mouseLocation
      stream.sample(position, at: time)
      selectClock(at: position)
    }
    let lights = stream.trace.frame(at: time, tint: settings.tint, reduced: reduced)
    if stream.trace.isIdle { clear() } else { render(lights) }
  }

  private func render(_ lights: [Light]) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for panel in panels { panel.render(lights) }
    CATransaction.commit()
  }
}
