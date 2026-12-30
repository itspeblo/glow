import CoreGraphics
import Foundation

// The artist's palette and the two premultiplied textures are shared by all displays.
// The halo has a transparent aperture. Only its optical rim and outer falloff are shaded.
enum Tint: Int, CaseIterable {
  case aurora, sunset, grove
  var name: String { ["极光", "晚霞", "青柠"][rawValue] }
  var design: Optics {
    switch self {
    case .aurora: Self.blue
    case .sunset: Self.rose
    case .grove: Self.mint
    }
  }
  private static let blue = Optics(0x58f5ff, 0x5266ff, 0xec93ff)
  private static let rose = Optics(0xffe99a, 0xff6a4e, 0xff62b9)
  private static let mint = Optics(0xd3ff85, 0x05cfa0, 0x48ccff)
  var colors: [CGColor] { design.colors }
  var gradient: CGGradient { design.spectrum }
}

private typealias RGB = SIMD3<Double>
private func rgb(_ value: Int) -> RGB {
  RGB(Double(value >> 16), Double(value >> 8 & 255), Double(value & 255)) / 255
}
private func interpolate(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * t }
private func gauss(_ x: Double) -> Double { exp(-x * x) }
private func color(_ p: RGB) -> CGColor { CGColor(srgbRed: p.x, green: p.y, blue: p.z, alpha: 1) }

// Immutable, including the two CGGradient references.
struct Optics: @unchecked Sendable {
  let colors: [CGColor]
  let spectrum: CGGradient
  let ribbon: RibbonInk
  let lens, wave: CGImage

  init(_ a: Int, _ b: Int, _ c: Int) {
    let ice = rgb(a)
    let ink = rgb(b)
    let pearl = rgb(c)
    let ramp = [color(ice), color(ink), color(pearl)]
    colors = ramp
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    spectrum = CGGradient(colorsSpace: srgb, colors: ramp as CFArray, locations: nil)!
    ribbon = RibbonInk(ice: ice, ink: ink, pearl: pearl)
    lens = Self.shade(ice, ink, pearl, expanding: false)
    wave = Self.shade(ice, ink, pearl, expanding: true)
  }

  // Angular dispersion, grazing highlights, inner reflection and a soft exterior bloom.
  // Drawing once at launch keeps the live path free of filters, offscreen shadows and trigonometry per pixel.
  private static func shade(_ ice: RGB, _ ink: RGB, _ pearl: RGB, expanding: Bool) -> CGImage {
    let n = expanding ? 352 : 256
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
      data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 4 * n,
      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let pixels = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let white = RGB(repeating: 1)
    let unit = (expanding ? 1.39 : 1.86) / (Double(n) * 0.5)
    let mid = (Double(n) - 1) * 0.5
    for j in 0..<n {
      let y = (mid - Double(j)) * unit
      for i in 0..<n {
        let x = (Double(i) - mid) * unit
        let r = hypot(x, y)
        guard r > 0.39 && r < (expanding ? 1.38 : 1.84) else { continue }
        let a = atan2(y, x)
        let d = r - 1
        let light = cos(a - 2.24)
        let peak = pow(abs(light), 19)
        let iris = interpolate(ink, light > 0 ? ice : pearl, pow(abs(light), 1.35))
        let highlight = pow(abs(cos(a - 2.40)), 115)
        let side = 0.5 + 0.5 * sin(3 * a + 0.9)
        var premul = RGB.zero
        var alpha = 0.0
        @inline(__always) func over(_ value: RGB, _ opacity: Double) {
          premul = premul * (1 - opacity) + value * opacity
          alpha += (1 - alpha) * opacity
        }
        if expanding {
          over(ink, 0.15 * gauss((d + 0.028) / 0.125))
          over(iris, (0.29 + 0.22 * peak) * gauss((d + 0.024) / 0.068))
          over(iris, (0.61 + 0.35 * peak) * gauss(d / (0.019 + 0.009 * peak)))
          over(white, (0.44 + 0.54 * peak) * gauss((d - 0.008) / 0.013))
        } else {
          let width = 0.039 + 0.024 * side + 0.019 * peak
          over(ink * 0.22, 0.19 * gauss((d + 0.025) / 0.18))
          over(iris, (0.125 + 0.20 * peak) * gauss(d / 0.39))
          over(iris, (0.28 + 0.16 * side) * gauss((d + 0.011) / 0.156))
          over(ink, 0.66 * gauss((d + 0.019) / (width * 1.36)))
          over(iris, 0.96 * gauss(d / width))
          over(white, (0.27 + 0.66 * peak) * gauss((d - 0.014) / (0.018 + peak * 0.018)))
          over(white, (0.20 + 0.46 * side) * gauss((d + width * 1.34) / 0.017))
          over(white, (0.24 + 0.44 * (1 - side)) * gauss((d - width * 1.18) / 0.017))
          over(white, 0.94 * highlight * gauss(d / 0.082))
        }
        let idx = (j * n + i) * 4
        pixels[idx] = UInt8(255 * premul.x + 0.5)
        pixels[idx + 1] = UInt8(255 * premul.y + 0.5)
        pixels[idx + 2] = UInt8(255 * premul.z + 0.5)
        pixels[idx + 3] = UInt8(255 * alpha + 0.5)
      }
    }
    return ctx.makeImage()!
  }
}

// The lookup table is a cross section of the ribbon at every distance along the stroke.
// It includes bloom, the glassy core and a thinner, offset filament. Sampling by arc
// length keeps a U-turn luminous even when both ends land on exactly the same pixel.
struct RibbonInk: Sendable {
  static let across = 384, along = 512
  // Integrated cross-sections. Adjacent differences give the ink covered
  // by a display pixel, even when the fine filament is narrower than one.
  // Individual sums may wrap. A single footprint spans at most 64 columns,
  // so its unsigned modular difference is always exact.
  typealias Sum = SIMD4<UInt16>
  static let columns = across + 1
  let integral: [Sum]

  fileprivate init(ice: RGB, ink: RGB, pearl: RGB) {
    let white = RGB(repeating: 1)
    var rows = [Sum](repeating: .zero, count: Self.columns * Self.along)
    for i in 0..<Self.along {
      let u = Double(i) / Double(Self.along - 1)
      let rise = 1 - exp(-u * 47)
      let weight = (1 - u) * (1 - u * u)
      let breadth = (1.05 + 4.1 * rise) * pow(1 - u, 0.93) * (0.91 + 0.09 * cos(u * 7.8))
      let curl = sin(u * 6.3) * (1 - u) * rise
      let glint = -4.6 * curl
      let wisp = 7.8 * curl + 1.35 * rise * weight
      let hue =
        u < 0.47
        ? interpolate(ice, ink, pow(u / 0.47, 1.14))
        : interpolate(ink, pearl, min(1, (u - 0.47) / 0.34))
      let lum = interpolate(hue, white, 0.43 * exp(-11 * u))
      for j in 0..<Self.across {
        let d = 32 * Double(j) / Double(Self.across - 1) - 16
        let local = (d - glint) / max(0.08, breadth)
        let glow =
          gauss((d - glint * 0.65) / (0.7 + rise * 1.25 + breadth * 1.36))
          * min(1, (16 - abs(d)) / 4) * rise
        let body = gauss(pow(abs(local), 2.6))
        let edge = gauss((d - glint - 0.76 * breadth) / 0.49)
        let key = gauss((d - glint - 0.16 * breadth * cos(9 * u)) / 0.58)
        let silk = gauss((d - wisp) / 0.79)
        let line = gauss((d - wisp) / 0.415)
        let pigment = interpolate(ink, lum, 0.30 + 0.70 * body)
        var p = pigment * (0.35 * glow)
        var alpha = 0.35 * glow
        @inline(__always) func over(_ c: RGB, _ a: Double) {
          p = p * (1 - a) + c * a
          alpha += (1 - alpha) * a
        }
        over(lum, 0.94 * body)
        over(white, edge * 0.38 + key * 0.50)
        over(interpolate(lum, ice, 0.28), 0.83 * silk)
        over(white, 0.58 * line)
        let f = (1 - pow(u, 3.25)) * (1 - 0.5 * pow(u, 5.0))
        let k = 255 * f
        let ink = Sum(
          UInt16(p.z * k + 0.5), UInt16(p.y * k + 0.5), UInt16(p.x * k + 0.5),
          UInt16(alpha * k + 0.5))
        let column = i * Self.columns + j
        rows[column + 1] = rows[column] &+ ink
      }
    }
    self.integral = rows
  }
}
