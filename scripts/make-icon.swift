// Draws the Sotto app icon: cream tile, ink waveform ending in a full stop.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

let cream = CGColor(red: 0xF4 / 255, green: 0xEF / 255, blue: 0xE6 / 255, alpha: 1)
let ink = CGColor(red: 0x15 / 255, green: 0x16 / 255, blue: 0x1A / 255, alpha: 1)

// Mark geometry (same as Sources/Sotto/SottoMark.swift), centred on the origin.
let bars: [(x: CGFloat, h: CGFloat)] = [(-38, 22), (-22, 50), (-6, 76), (10, 40)]
let barWidth: CGFloat = 10
let dot = (x: CGFloat(34), r: CGFloat(5))
let markBounds = CGRect(x: -38, y: -38, width: 77, height: 76)

func markPath(in rect: CGRect) -> CGPath {
    let s = min(rect.width / markBounds.width, rect.height / markBounds.height)
    let ox = rect.midX - markBounds.midX * s
    let oy = rect.midY - markBounds.midY * s
    let p = CGMutablePath()
    let r = barWidth * s * 0.499
    for b in bars {
        p.addRoundedRect(in: CGRect(x: ox + b.x * s, y: oy - b.h / 2 * s, width: barWidth * s, height: b.h * s),
                         cornerWidth: r, cornerHeight: r)
    }
    p.addEllipse(in: CGRect(x: ox + (dot.x - dot.r) * s, y: oy - dot.r * s, width: dot.r * 2 * s, height: dot.r * 2 * s))
    return p
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(px) / 1024
    ctx.scaleBy(x: k, y: k)

    // macOS icon grid: 824pt tile centred in a 1024 canvas.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: CGColor(gray: 0, alpha: 0.25))
    ctx.addPath(tilePath)
    ctx.setFillColor(cream)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(tilePath)
    ctx.setStrokeColor(ink.copy(alpha: 0.08)!)
    ctx.setLineWidth(3)
    ctx.strokePath()

    ctx.addPath(markPath(in: tile.insetBy(dx: 205, dy: 205)))
    ctx.setFillColor(ink)
    ctx.fillPath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in sizes {
    try render(px).write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
