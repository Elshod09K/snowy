// Draws this fork's app icon into an .iconset folder: swift scripts/render-icon.swift <folder>
import AppKit

func draw(_ pixels: Int) -> Data? {
    let s = CGFloat(pixels)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    // macOS icon grid: the tile fills 824 of 1024 points with a 185-point corner.
    let tile = CGRect(x: s * 0.0977, y: s * 0.0977, width: s * 0.8047, height: s * 0.8047)
    let shape = CGPath(roundedRect: tile, cornerWidth: s * 0.1807, cornerHeight: s * 0.1807, transform: nil)
    c.addPath(shape)
    c.clip()
    let sky = CGGradient(colorsSpace: space, colors: [
        CGColor(red: 0.04, green: 0.09, blue: 0.20, alpha: 1), CGColor(red: 0.12, green: 0.30, blue: 0.55, alpha: 1),
        CGColor(red: 0.36, green: 0.62, blue: 0.88, alpha: 1)] as CFArray, locations: [0, 0.6, 1])!
    c.drawLinearGradient(sky, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

    c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
    for (x, y, r) in [(0.24, 0.80, 0.014), (0.78, 0.76, 0.018), (0.70, 0.56, 0.011), (0.20, 0.52, 0.013),
                      (0.83, 0.40, 0.012), (0.33, 0.66, 0.009), (0.62, 0.84, 0.010)] as [(CGFloat, CGFloat, CGFloat)] {
        c.fillEllipse(in: CGRect(x: s * (x - r), y: s * (y - r), width: s * r * 2, height: s * r * 2))
    }

    // A six-armed snowflake.
    let centre = CGPoint(x: s * 0.5, y: s * 0.58), arm = s * 0.215
    c.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(s * 0.034)
    for k in 0..<6 {
        let a = CGFloat(k) * .pi / 3 + .pi / 2
        let tip = CGPoint(x: centre.x + cos(a) * arm, y: centre.y + sin(a) * arm)
        c.move(to: centre)
        c.addLine(to: tip)
        for (along, length) in [(0.55, 0.30), (0.80, 0.19)] as [(CGFloat, CGFloat)] {
            let p = CGPoint(x: centre.x + cos(a) * arm * along, y: centre.y + sin(a) * arm * along)
            for side in [-1.0, 1.0] as [CGFloat] {
                let b = a + side * .pi / 3
                c.move(to: p)
                c.addLine(to: CGPoint(x: p.x + cos(b) * arm * length, y: p.y + sin(b) * arm * length))
            }
        }
    }
    c.strokePath()

    // The drift it lands on.
    let drift = CGMutablePath()
    drift.move(to: CGPoint(x: tile.minX, y: tile.minY))
    drift.addLine(to: CGPoint(x: tile.minX, y: s * 0.27))
    drift.addCurve(to: CGPoint(x: s * 0.52, y: s * 0.25), control1: CGPoint(x: s * 0.24, y: s * 0.37),
                   control2: CGPoint(x: s * 0.38, y: s * 0.22))
    drift.addCurve(to: CGPoint(x: tile.maxX, y: s * 0.31), control1: CGPoint(x: s * 0.66, y: s * 0.28),
                   control2: CGPoint(x: s * 0.78, y: s * 0.38))
    drift.addLine(to: CGPoint(x: tile.maxX, y: tile.minY))
    drift.closeSubpath()
    c.addPath(drift)
    c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    c.fillPath()
    guard let image = c.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
}

guard CommandLine.arguments.count == 2 else { fatalError("usage: render-icon.swift <iconset folder>") }
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    guard let png = draw(points * scale) else { fatalError("could not draw") }
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try png.write(to: folder.appendingPathComponent(name))
}
