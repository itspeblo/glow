// Build tool. Draw every point size directly at its native pixel density.
import Foundation
import CoreGraphics
import ImageIO

private let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

private func ink(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    let channels = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: rgb, components: channels + [a])!
}

private func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
}

// The two cubic segments at each corner ease into the flat edges.
private func tile() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: -412))
    for i in 0..<4 {
        let t = CGAffineTransform(rotationAngle: CGFloat(i) * .pi / 2)
        path.addLine(to: CGPoint(x: 124, y: -412), transform: t)
        path.addCurve(to: CGPoint(x: 355, y: -355),
                      control1: CGPoint(x: 252, y: -412), control2: CGPoint(x: 305, y: -405), transform: t)
        path.addCurve(to: CGPoint(x: 412, y: -124),
                      control1: CGPoint(x: 405, y: -305), control2: CGPoint(x: 412, y: -252), transform: t)
    }
    path.closeSubpath()
    return path
}

private func pointer() -> CGPath {
    let points: [CGPoint] = [
        .init(x: -136, y: -180), .init(x: 211, y: 38), .init(x: 56, y: 56),
        .init(x: 162, y: 243), .init(x: 64, y: 294),
        .init(x: -41, y: 106), .init(x: -136, y: 181)
    ]
    let path = CGMutablePath()
    path.move(to: CGPoint(x: -136, y: 0))
    for (i, p) in points.enumerated() {
        path.addArc(tangent1End: p, tangent2End: points[(i + 1) % points.count], radius: 12)
    }
    path.closeSubpath()
    return path
}

private func spark() -> CGPath {
    let path = CGMutablePath()
    for i in 0..<4 {
        let t = CGAffineTransform(translationX: 205, y: -214).rotated(by: CGFloat(i) * .pi / 2)
            .scaledBy(x: 0.87, y: 0.87)
        if i == 0 { path.move(to: CGPoint(x: -6, y: -89), transform: t) }
        path.addQuadCurve(to: CGPoint(x: 6, y: -89), control: CGPoint(x: 0, y: -110), transform: t)
        path.addCurve(to: CGPoint(x: 89, y: -6),
                      control1: CGPoint(x: 22, y: -28), control2: CGPoint(x: 28, y: -22), transform: t)
    }
    path.closeSubpath()
    return path
}

private func render(_ pixels: Int) -> CGImage {
    let scale = CGFloat(pixels) / 1024
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                      bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: CGFloat(pixels) / 2, y: CGFloat(pixels) / 2)
    c.scaleBy(x: scale, y: -scale)

    func fill(_ path: CGPath, _ colors: [Int], from: CGPoint, to: CGPoint) {
        c.saveGState()
        c.addPath(path)
        c.clip()
        c.drawLinearGradient(gradient(colors.map { ink($0) }), start: from, end: to,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    func shadow(_ path: CGPath, _ color: CGColor, blur: CGFloat, drop: CGFloat = 0) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: color)
        c.setFillColor(color)
        c.addPath(path)
        c.fillPath()
        c.restoreGState()
    }

    let plate = tile()
    shadow(plate, ink(0x000416, 0.35), blur: 31, drop: 15)
    fill(plate, [0x263b60, 0x0a142e, 0x171338], from: .init(x: -170, y: -412), to: .init(x: 190, y: 410))
    c.addPath(plate)
    c.clip()
    if pixels >= 64 {
        c.addPath(plate)
        c.setLineWidth(8)
        c.setStrokeColor(ink(0xb7d8ff, 0.19))
        c.strokePath()
    }

    let arc = CGMutablePath()
    arc.addArc(center: CGPoint(x: 0, y: -10), radius: 262, startAngle: -0.35, endAngle: 5.06, clockwise: false)
    let ring = arc.copy(strokingWithWidth: pixels <= 32 ? 66 : 51, lineCap: .round, lineJoin: .round, miterLimit: 1)
    if pixels >= 48 {
        shadow(ring, ink(0x467aff, 0.7), blur: 95)
        shadow(ring, ink(0x67bcff, 0.55), blur: 28)
    }
    fill(ring, [0x6dfff7, 0x42bcff, 0x8279ff, 0xe7acff],
         from: .init(x: -198, y: -195), to: .init(x: 213, y: 214))

    let star = spark()
    shadow(star, ink(0x98deff, 0.9), blur: 38)
    fill(star, [0xffffff, 0xbcefff], from: .init(x: 193, y: -280), to: .init(x: 193, y: -120))
    let cursor = pointer()
    shadow(cursor, ink(0x040520, 0.95), blur: 29, drop: 11)
    fill(cursor, [0xffffff, 0xffffff, 0xc6dbff], from: .init(x: -92, y: -126), to: .init(x: 62, y: 290))
    return c.makeImage()!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: Icon <destination.iconset>\n".utf8))
    exit(64)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for density in 1...2 {
        let file = "icon_\(size)x\(size)\(density == 2 ? "@2x" : "").png"
        let url = folder.appendingPathComponent(file)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, render(size * density), nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
}
