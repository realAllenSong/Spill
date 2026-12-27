import AppKit

/// Spill's mark, drawn in code so the app icon, the menu bar glyph and the README art share one geometry:
/// a slim bar with the camera notch cut into its top edge, and one drop spilling out through the notch.
/// Colours are the design zen: warm paper, ink, one terracotta accent.
enum Art {
    static let paper = CGColor(srgbRed: 0xF7 / 255, green: 0xF5 / 255, blue: 0xF1 / 255, alpha: 1)
    static let paperLow = CGColor(srgbRed: 0xE3 / 255, green: 0xDE / 255, blue: 0xD5 / 255, alpha: 1)
    static let ink = CGColor(srgbRed: 0x1F / 255, green: 0x1D / 255, blue: 0x1A / 255, alpha: 1)
    static let accent = CGColor(srgbRed: 0xC2 / 255, green: 0x56 / 255, blue: 0x2F / 255, alpha: 1)

    // MARK: - The mark (unit space)

    /// The mark lives in a box 100 units wide, origin top-left, y down: a black pill (the notch, grown) and
    /// menu bar items tumbling out of it, one of them in the accent colour. The icon draws five tiles, the
    /// menu bar glyph three bigger ones so it survives 16 points.
    struct Style {
        var pill: CGRect
        var tiles: [Tile]
        var height: Double

        static let icon = Style(
            pill: CGRect(x: 15, y: 0, width: 70, height: 17),
            tiles: [
                Tile(x: 41, y: 29, size: 17, turn: -10),
                Tile(x: 62, y: 38, size: 17, turn: 12, accent: true),
                Tile(x: 31, y: 52, size: 17, turn: 8),
                Tile(x: 68, y: 63, size: 17, turn: -9),
                Tile(x: 47, y: 76, size: 17, turn: 5),
            ],
            height: 85)
        static let glyph = Style(
            pill: CGRect(x: 6, y: 0, width: 88, height: 24),
            tiles: [
                Tile(x: 31, y: 40, size: 24, turn: -8),
                Tile(x: 68, y: 46, size: 24, turn: 9),
                Tile(x: 48, y: 69, size: 24, turn: -4),
            ],
            height: 82)
    }

    struct Tile {
        var x: Double, y: Double, size: Double, turn: Double
        var accent = false
    }

    private static func pillPath(_ s: Style, _ t: (CGFloat, CGFloat) -> CGPoint) -> CGPath {
        let a = t(s.pill.minX, s.pill.minY), b = t(s.pill.maxX, s.pill.maxY)
        return CGPath(roundedRect: CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y),
                      cornerWidth: (b.y - a.y) / 2, cornerHeight: (b.y - a.y) / 2, transform: nil)
    }

    /// Draws one tile (a rotated rounded square) with `fill`, optionally with a soft shadow.
    private static func drawTile(_ tile: Tile, in ctx: CGContext, unit: CGFloat, origin: CGPoint, fill: CGColor,
                                 shadow: Bool, stroke: CGColor? = nil) {
        let size = CGFloat(tile.size) * unit
        let center = CGPoint(x: origin.x + CGFloat(tile.x) * unit, y: origin.y + CGFloat(tile.y) * unit)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: CGFloat(tile.turn) * .pi / 180)
        let rect = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        let path = CGPath(roundedRect: rect, cornerWidth: size * 0.27, cornerHeight: size * 0.27, transform: nil)
        if shadow { ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.9), blur: unit * 2.2, color: CGColor(gray: 0, alpha: 0.22)) }
        ctx.addPath(path)
        ctx.setFillColor(fill)
        ctx.fillPath()
        ctx.restoreGState()
        if let stroke {
            ctx.saveGState()
            ctx.translateBy(x: center.x, y: center.y)
            ctx.rotate(by: CGFloat(tile.turn) * .pi / 180)
            ctx.addPath(path)
            ctx.setStrokeColor(stroke)
            ctx.setLineWidth(max(1, unit * 0.18))
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // MARK: - App icon

    /// The macOS app icon on a transparent 1024 canvas (824 pt body, the standard margin and shadow).
    static func drawIcon(in ctx: CGContext, canvas: CGFloat) {
        let k = canvas / 1024
        ctx.saveGState()
        ctx.scaleBy(x: k, y: k)
        // CoreGraphics is y-up; work in a y-down space.
        ctx.translateBy(x: 0, y: 1024)
        ctx.scaleBy(x: 1, y: -1)

        let squircle = superellipse(center: CGPoint(x: 512, y: 512), half: 412, exponent: 5)

        // Shadow under the body.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.30))
        ctx.addPath(squircle)
        ctx.setFillColor(paper)
        ctx.fillPath()
        ctx.restoreGState()

        // Paper, a hair darker toward the bottom.
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            CGColor(srgbRed: 0xF5 / 255, green: 0xF2 / 255, blue: 0xEC / 255, alpha: 1), paperLow,
        ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
        ctx.restoreGState()
        ctx.addPath(squircle)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.07))
        ctx.setLineWidth(2)
        ctx.strokePath()

        // The mark: 100 units -> 620 px, centred in the body.
        let style = Style.icon
        let unit: CGFloat = 6.2
        let origin = CGPoint(x: 512 - 50 * unit, y: 512 - CGFloat(style.height) * unit / 2)
        let t: (CGFloat, CGFloat) -> CGPoint = { CGPoint(x: origin.x + $0 * unit, y: origin.y + $1 * unit) }
        for tile in style.tiles {
            drawTile(tile, in: ctx, unit: unit, origin: origin, fill: tile.accent ? accent : CGColor(gray: 1, alpha: 1),
                     shadow: true, stroke: tile.accent ? nil : CGColor(gray: 0, alpha: 0.07))
        }
        ctx.addPath(pillPath(style, t))
        ctx.setFillColor(ink)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// The icon for the app's own windows. Drawn once at full size into pixels: a shadow's blur does not scale with
    /// the drawing, so drawn small it would run past the edge and be cut off square.
    static let icon: NSImage = {
        guard let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return NSImage() }
        drawIcon(in: ctx, canvas: 1024)
        return ctx.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) } ?? NSImage()
    }()

    /// Writes the app icon as PNG pixels (no scaling of an NSImage, exactly `canvas` pixels square).
    static func writeIconPNG(to url: URL, canvas: Int) throws {
        guard let ctx = CGContext(data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              true else { throw CocoaError(.fileWriteUnknown) }
        drawIcon(in: ctx, canvas: CGFloat(canvas))
        guard let cg = ctx.makeImage(),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    /// An `.iconset` folder's worth of PNGs: write them, then `iconutil -c icns`.
    static func writeIconset(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sizes: [(String, Int)] = [
            ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
            ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024),
        ]
        for (name, px) in sizes { try writeIconPNG(to: dir.appendingPathComponent("icon_\(name).png"), canvas: px) }
    }

    // MARK: - Menu bar glyph

    /// Template image for the status item: the pill and the tiles falling out of it, one colour.
    static func glyph(width: CGFloat = 22, height: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let style = Style.glyph
            let unit = rect.width * 0.92 / 100
            let origin = CGPoint(x: rect.width * 0.04, y: (rect.height - CGFloat(style.height) * unit) / 2)
            let t: (CGFloat, CGFloat) -> CGPoint = { CGPoint(x: origin.x + $0 * unit, y: origin.y + $1 * unit) }
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.addPath(pillPath(style, t))
            ctx.fillPath()
            for tile in style.tiles { drawTile(tile, in: ctx, unit: unit, origin: origin, fill: CGColor(gray: 0, alpha: 1), shadow: false) }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The glyph at 1x/2x/16x on light and dark menu bars, for checking by eye.
    static func writeGlyphPreview(to url: URL) throws {
        let w = 640, h = 320
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        let gctx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gctx
        for (i, dark) in [false, true].enumerated() {
            let r = NSRect(x: CGFloat(i) * 320, y: 0, width: 320, height: 320)
            (dark ? NSColor(srgbRed: 0.12, green: 0.11, blue: 0.1, alpha: 1) : NSColor(srgbRed: 0.97, green: 0.96, blue: 0.94, alpha: 1)).setFill()
            r.fill()
            let tint = dark ? NSColor.white : NSColor.black
            let g = glyph()
            // big
            let ar = g.size.width / g.size.height
            tinted(g, tint).draw(in: NSRect(x: r.minX + 20, y: 90, width: 280, height: 280 / ar))
            // 2x pixel density (what a Retina menu bar shows) and 1x
            tinted(g, tint).draw(in: NSRect(x: r.minX + 20, y: 20, width: g.size.width * 2, height: g.size.height * 2))
            tinted(g, tint).draw(in: NSRect(x: r.minX + 90, y: 28, width: g.size.width, height: g.size.height))
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = ctx.makeImage(),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        let out = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceIn)
            return true
        }
        return out
    }

    // MARK: - Helpers

    private static func superellipse(center: CGPoint, half: CGFloat, exponent n: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let steps = 360
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let c = cos(a), s = sin(a)
            let x = center.x + half * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
            let y = center.y + half * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        p.closeSubpath()
        return p
    }
}
