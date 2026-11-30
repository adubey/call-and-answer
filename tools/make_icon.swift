// Draws the app icon: a rainbow xylophone (violet = longest/lowest bar, crimson = shortest).
// Usage: swift tools/make_icon.swift <output-dir.iconset>
import AppKit

let colors: [(CGFloat, CGFloat, CGFloat)] = [
    (0.60, 0.22, 1.00), (0.10, 0.30, 1.00), (0.00, 0.80, 0.72), (0.10, 0.82, 0.15),
    (1.00, 0.90, 0.00), (1.00, 0.55, 0.00), (1.00, 0.12, 0.08), (0.86, 0.08, 0.26),
]

func draw(size px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let gc = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gc
    let ctx = gc.cgContext
    let s = CGFloat(px)
    func R(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
    }
    let space = CGColorSpaceCreateDeviceRGB()

    // Background tile
    let tile = R(0.1, 0.1, 0.8, 0.8)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 0.18 * s, cornerHeight: 0.18 * s, transform: nil)
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [
        CGColor(red: 0.20, green: 0.22, blue: 0.46, alpha: 1),
        CGColor(red: 0.07, green: 0.08, blue: 0.22, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0.5 * s, y: 0.9 * s), end: CGPoint(x: 0.5 * s, y: 0.1 * s), options: [])
    ctx.restoreGState()

    // Two wooden rails under the bars
    let cy: CGFloat = 0.47
    ctx.setFillColor(CGColor(red: 0.62, green: 0.42, blue: 0.26, alpha: 1))
    for dy in [-0.115, 0.115] as [CGFloat] {
        ctx.addPath(CGPath(roundedRect: R(0.155, cy + dy - 0.012, 0.69, 0.024),
                           cornerWidth: 0.012 * s, cornerHeight: 0.012 * s, transform: nil))
        ctx.fillPath()
    }

    // Eight bars, longest (violet, left) to shortest (crimson, right)
    let barW: CGFloat = 0.064, gap: CGFloat = 0.0185, x0: CGFloat = 0.18
    for i in 0..<8 {
        let h = 0.50 - CGFloat(i) * 0.034
        let rect = R(x0 + CGFloat(i) * (barW + gap), cy - h / 2, barW, h)
        let (r, g, b) = colors[i]
        let path = CGPath(roundedRect: rect, cornerWidth: 0.014 * s, cornerHeight: 0.014 * s, transform: nil)
        ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1))
        ctx.addPath(path); ctx.fillPath()
        // soft highlight on the left half
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width * 0.42, height: rect.height))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.18))
        ctx.fill(CGRect(x: rect.maxX - rect.width * 0.18, y: rect.minY, width: rect.width * 0.18, height: rect.height))
        ctx.restoreGState()
        // mounting holes where the bar crosses the rails
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
        for dy in [-0.115, 0.115] as [CGFloat] {
            let d = 0.016 * s
            ctx.fillEllipse(in: CGRect(x: rect.midX - d / 2, y: (cy + dy) * s - d / 2, width: d, height: d))
        }
    }
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
                   ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
                   ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(size: px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
