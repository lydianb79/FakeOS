// Draws the DMG window background. Usage: swift dmg/background.swift <output folder>
// Writes background.png (1x) and background@2x.png; make-dmg.sh merges them into one Retina TIFF.
//
// Layout, in points from the top-left. Keep in step with the icon positions in layout.swift:
//   window 660×440, 128 pt icons centred at (180, 205) and (480, 205).
// Finder's optional tab and path bars take up to 70 pt off the bottom, so keep content above y = 360.
// The canvas is larger than the window, so enlarging the window never uncovers bare white.
import AppKit

let size = CGSize(width: 1000, height: 640)
let window = CGSize(width: 660, height: 440)
let icons = [CGPoint(x: 180, y: 205), CGPoint(x: 480, y: 205)]
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func radial(_ ctx: CGContext, _ center: CGPoint, _ radius: CGFloat, _ color: CGColor) {
    let g = CGGradient(colorsSpace: srgb, colors: [color, color.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

func text(_ s: String, _ font: NSFont, _ color: CGColor, centerX: CGFloat, top: CGFloat, dx: CGFloat = 0) {
    let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color)!])
    a.draw(at: CGPoint(x: centerX - a.size().width / 2 + dx, y: top))
}

/// Draws `body` with the icon's cyan/red split, with some slices knocked sideways.
func glitch(_ ctx: CGContext, split: CGFloat, slices: [(y: CGFloat, h: CGFloat, dx: CGFloat)], _ body: (CGColor) -> Void) {
    ctx.saveGState()
    ctx.setBlendMode(.screen)
    ctx.translateBy(x: -split, y: 0); body(c(0.1, 0.95, 1.0, 0.7))
    ctx.translateBy(x: 2 * split, y: 0); body(c(1.0, 0.12, 0.25, 0.8))
    ctx.restoreGState()
    var y: CGFloat = 0
    var keep: [CGRect] = []
    for s in slices {
        keep.append(CGRect(x: 0, y: y, width: size.width, height: s.y - y))
        y = s.y + s.h
    }
    keep.append(CGRect(x: 0, y: y, width: size.width, height: size.height - y))
    ctx.saveGState()
    ctx.clip(to: keep); body(c(1, 1, 1))
    ctx.restoreGState()
    for s in slices {
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: s.y, width: size.width, height: s.h))
        ctx.translateBy(x: s.dx, y: 0); body(c(1, 1, 1))
        ctx.restoreGState()
    }
}

func draw(_ ctx: CGContext) {
    // the dusk wallpaper from the game
    let sky = CGGradient(colorsSpace: srgb, colors: [c(0.22, 0.15, 0.48), c(0.11, 0.08, 0.31), c(0.04, 0.03, 0.14)] as CFArray,
                         locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: window.height), options: [.drawsAfterEndLocation])
    radial(ctx, CGPoint(x: 120, y: 90), 340, c(0.62, 0.33, 0.80, 0.75))
    radial(ctx, CGPoint(x: 640, y: -10), 320, c(1.00, 0.62, 0.56, 0.65))
    radial(ctx, CGPoint(x: 540, y: 400), 330, c(0.22, 0.30, 0.85, 0.50))
    let ribbon = CGMutablePath()
    ribbon.move(to: CGPoint(x: -80, y: 330))
    ribbon.addCurve(to: CGPoint(x: 760, y: 90), control1: CGPoint(x: 220, y: 110), control2: CGPoint(x: 420, y: 330))
    for (w, a) in [(110.0, 0.06), (32.0, 0.07)] as [(CGFloat, CGFloat)] {
        ctx.addPath(ribbon)
        ctx.setLineWidth(w)
        ctx.setStrokeColor(c(1, 0.88, 0.95, a))
        ctx.strokePath()
    }

    // Label plates. Finder draws labels black or white depending on the Mac's appearance;
    // this mauve has a luminance of about 0.18, where both have the same (4.5:1) contrast.
    for p in icons {
        let r = CGRect(x: p.x - 62, y: p.y + 69, width: 124, height: 25)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.setFillColor(c(0.62, 0.365, 0.62))
        ctx.fillPath()
    }

    // arrow
    let mid = (icons[0].x + icons[1].x) / 2, y = icons[0].y
    glitch(ctx, split: 2.5, slices: [(y - 11, 5, 9), (y + 6, 4, -7)]) { color in
        let p = CGMutablePath()
        p.move(to: CGPoint(x: mid - 38, y: y)); p.addLine(to: CGPoint(x: mid + 34, y: y))
        p.move(to: CGPoint(x: mid + 14, y: y - 21)); p.addLine(to: CGPoint(x: mid + 36, y: y)); p.addLine(to: CGPoint(x: mid + 14, y: y + 21))
        ctx.addPath(p)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(6); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    // words
    let title = NSFont.systemFont(ofSize: 25, weight: .semibold)
    glitch(ctx, split: 1.25, slices: [(57, 2.5, 3)]) { text("Drag Fake OS onto Applications", title, $0, centerX: window.width / 2, top: 36) }
    text("let me in", NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), c(1, 0.25, 0.32, 0.6), centerX: window.width / 2, top: 324)

    // scanlines
    ctx.setFillColor(c(0, 0, 0, 0.07))
    for sy in stride(from: CGFloat(0), to: size.height, by: 4) { ctx.fill(CGRect(x: 0, y: sy, width: size.width, height: 1)) }
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
for scale in [1, 2] {
    let w = Int(size.width) * scale, h = Int(size.height) * scale
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))   // top-left origin, like Finder
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    draw(ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    rep.size = size   // 72 or 144 dpi, which is how Finder tells the two apart
    try rep.representation(using: .png, properties: [:])!
        .write(to: out.appendingPathComponent(scale == 1 ? "background.png" : "background@2x.png"))
}
