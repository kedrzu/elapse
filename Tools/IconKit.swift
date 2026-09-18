//
//  IconKit.swift
//  Shared geometry and rendering plumbing for the icon tools.
//
//  Compiled into each tool rather than duplicated: the exploration renderers and
//  the shipping renderer used to carry their own copies of the squircle and the
//  background gradient, and had already drifted apart (0.30/0.34/0.40 here,
//  0.34/0.38/0.44 there). One canvas, one definition.
//
//  No top-level code lives in this file — the tools are built with `swiftc`, so
//  each one supplies its own `@main`.
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - Canvas

/// Apple's app-icon corner radius is ~22.37% of the side length.
let cornerRatio: CGFloat = 0.2237

/// Artwork should stay inside this radius from the centre so nothing clips at the
/// corners or crowds the edge.
let safeRatio: CGFloat = 0.402

/// Superellipse approximation of the continuous-curvature squircle. Apple's canvas
/// is not a plain rounded rect, and `CGPath(roundedRect:)` would show it.
func squirclePath(in rect: CGRect, exponent n: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let a = rect.width / 2, b = rect.height / 2
    let cx = rect.midX, cy = rect.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * pow(abs(ct), 2 / n) * (ct < 0 ? -1 : 1)
        let y = cy + b * pow(abs(st), 2 / n) * (st < 0 ? -1 : 1)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

// MARK: - Colour

func ink(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
}

/// A background wash: a vertical gradient through `stops`, clipped to the squircle,
/// finished with a faint top-edge sheen the way glass catches light.
struct Background {
    let name: String
    let stops: [CGColor]
    /// Gradient axis in unit canvas coordinates. The default runs top to bottom;
    /// a diagonal axis gives three-stop palettes more room to separate.
    var start = CGPoint(x: 0.5, y: 1.0)
    var end = CGPoint(x: 0.5, y: 0.0)
    var sheen: CGFloat = 0.14

    /// The shared neutral used while shapes are being compared, so the judgement
    /// is about form and not colour.
    static let neutral = Background(name: "neutral",
                                    stops: [CGColor(srgbRed: 0.30, green: 0.34, blue: 0.40, alpha: 1),
                                            CGColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1)])
}

func drawBackground(_ ctx: CGContext, _ rect: CGRect, _ bg: Background = .neutral) {
    ctx.saveGState()
    ctx.addPath(squirclePath(in: rect))
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let locations = (0..<bg.stops.count).map { CGFloat($0) / CGFloat(max(bg.stops.count - 1, 1)) }
    let gradient = CGGradient(colorsSpace: space, colors: bg.stops as CFArray, locations: locations)!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: rect.minX + bg.start.x * rect.width,
                                          y: rect.minY + bg.start.y * rect.height),
                           end: CGPoint(x: rect.minX + bg.end.x * rect.width,
                                        y: rect.minY + bg.end.y * rect.height),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    let sheen = CGGradient(colorsSpace: space,
                           colors: [ink(bg.sheen), ink(0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen,
                           start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.midY),
                           options: [])
    ctx.restoreGState()
}

// MARK: - Stroke geometry
//
// Core Graphics strokes at a constant width, which is exactly what a static icon
// should not do: a line that thickens as it travels has direction, and direction
// is the whole point here. So the varying-width strokes are built as filled
// ribbons instead.

/// Points along a circular arc. Angles in radians, Core Graphics convention
/// (0 = east, increasing counter-clockwise), so a clockwise sweep runs `to < from`.
func arcPoints(center c: CGPoint, radius r: CGFloat,
               from a0: CGFloat, to a1: CGFloat, steps: Int = 180) -> [CGPoint] {
    (0...steps).map { i in
        let a = a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)
        return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
    }
}

/// Points along an Archimedean spiral: radius grows linearly with angle.
func spiralPoints(center c: CGPoint, from r0: CGFloat, to r1: CGFloat,
                  startAngle a0: CGFloat, turns: CGFloat, steps: Int = 400) -> [CGPoint] {
    (0...steps).map { i in
        let t = CGFloat(i) / CGFloat(steps)
        let a = a0 - t * turns * 2 * .pi          // clockwise, the way time is drawn
        let r = r0 + (r1 - r0) * t
        return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
    }
}

/// Fills a polyline as a ribbon whose width is interpolated from `w0` to `w1`.
///
/// The caps are filled as separate discs rather than folded into the ribbon path:
/// a disc added to the same path can wind against the ribbon and punch a hole in
/// the overlap. Separate fills of the same opaque colour simply merge.
func fillTapered(_ ctx: CGContext, _ pts: [CGPoint],
                 from w0: CGFloat, to w1: CGFloat, caps: Bool = true) {
    guard pts.count >= 2 else { return }
    var outer: [CGPoint] = [], inner: [CGPoint] = []
    outer.reserveCapacity(pts.count)
    inner.reserveCapacity(pts.count)
    for i in pts.indices {
        let prev = pts[max(i - 1, 0)]
        let next = pts[min(i + 1, pts.count - 1)]
        var tx = next.x - prev.x, ty = next.y - prev.y
        let len = max(hypot(tx, ty), 1e-9)
        tx /= len; ty /= len
        let h = (w0 + (w1 - w0) * CGFloat(i) / CGFloat(pts.count - 1)) / 2
        outer.append(CGPoint(x: pts[i].x - ty * h, y: pts[i].y + tx * h))
        inner.append(CGPoint(x: pts[i].x + ty * h, y: pts[i].y - tx * h))
    }
    let ribbon = CGMutablePath()
    ribbon.move(to: outer[0])
    for q in outer.dropFirst() { ribbon.addLine(to: q) }
    for q in inner.reversed() { ribbon.addLine(to: q) }
    ribbon.closeSubpath()
    ctx.addPath(ribbon)
    ctx.fillPath()

    if caps {
        fillDot(ctx, at: pts[0], radius: w0 / 2)
        fillDot(ctx, at: pts[pts.count - 1], radius: w1 / 2)
    }
}

func fillDot(_ ctx: CGContext, at p: CGPoint, radius r: CGFloat) {
    ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
}

func strokeArc(_ ctx: CGContext, center c: CGPoint, radius r: CGFloat,
               from a0: CGFloat, to a1: CGFloat, width: CGFloat, round: Bool = true) {
    ctx.setLineWidth(width)
    ctx.setLineCap(round ? .round : .butt)
    ctx.addArc(center: c, radius: r, startAngle: a0, endAngle: a1, clockwise: a1 < a0)
    ctx.strokePath()
    ctx.setLineCap(.butt)
}

func strokeLine(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint, width: CGFloat, round: Bool = true) {
    ctx.setLineWidth(width)
    ctx.setLineCap(round ? .round : .butt)
    ctx.move(to: a)
    ctx.addLine(to: b)
    ctx.strokePath()
    ctx.setLineCap(.butt)
}

func deg(_ d: CGFloat) -> CGFloat { d * .pi / 180 }

// MARK: - Concepts

/// A candidate glyph. `draw` receives a context whose canvas is `s` points square,
/// with the background already laid down, and works in absolute coordinates so it
/// can be written as fractions of `s`.
struct Concept {
    let slug: String
    let title: String
    let blurb: String
    let draw: (CGContext, CGFloat) -> Void
}

// MARK: - Rendering plumbing

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    return ctx
}

/// Each size is drawn from scratch rather than downscaled — for geometry made of
/// arcs and strokes, per-size rendering keeps edges on pixel boundaries and the
/// 16pt version legible.
func renderIcon(_ concept: Concept, size: CGFloat, background: Background = .neutral) -> CGImage {
    let px = Int(size)
    let ctx = makeContext(px, px)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    drawBackground(ctx, rect, background)
    ctx.saveGState()
    concept.draw(ctx, size)
    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func drawText(_ ctx: CGContext, _ text: String, at point: CGPoint, size: CGFloat,
              weight: NSFont.Weight, color: NSColor, centeredIn width: CGFloat? = nil) {
    let saved = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
    ]
    let string = NSAttributedString(string: text, attributes: attrs)
    var origin = point
    if let width {
        origin.x = point.x + (width - string.size().width) / 2
    }
    string.draw(at: origin)
    NSGraphicsContext.current = saved
}

// MARK: - Sheets

let sheetBackdrop = CGColor(srgbRed: 0.08, green: 0.09, blue: 0.10, alpha: 1)

/// A grid of candidates at a size where the composition can be judged.
func renderContactSheet(_ concepts: [Concept], title: String, columns: Int,
                        backgrounds: [Background] = [.neutral], to url: URL) {
    let cols = columns
    let rows = Int(ceil(Double(concepts.count) / Double(cols)))
    let tile: CGFloat = 320, gap: CGFloat = 32, pad: CGFloat = 46
    let captionH: CGFloat = 74
    let w = pad * 2 + CGFloat(cols) * tile + CGFloat(cols - 1) * gap
    let h = pad * 2 + CGFloat(rows) * (tile + captionH) + CGFloat(rows - 1) * gap + 78
    let ctx = makeContext(Int(w), Int(h))
    ctx.setFillColor(sheetBackdrop)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    drawText(ctx, title, at: CGPoint(x: pad, y: h - 62), size: 30, weight: .semibold, color: .white)

    for (i, concept) in concepts.enumerated() {
        let col = i % cols, row = i / cols
        let x = pad + CGFloat(col) * (tile + gap)
        let y = h - 96 - CGFloat(row + 1) * (tile + captionH) - CGFloat(row) * gap
        let bg = backgrounds[i % backgrounds.count]
        let icon = renderIcon(concept, size: 1024, background: bg)
        ctx.draw(icon, in: CGRect(x: x, y: y + captionH, width: tile, height: tile))
        drawText(ctx, concept.title, at: CGPoint(x: x, y: y + 40), size: 21,
                 weight: .medium, color: .white, centeredIn: tile)
        drawText(ctx, concept.blurb, at: CGPoint(x: x, y: y + 14), size: 15,
                 weight: .regular, color: NSColor(white: 1, alpha: 0.5), centeredIn: tile)
    }
    writePNG(ctx.makeImage()!, to: url)
}

/// The size that kills icons: a Finder list row. If it does not survive 16pt, it
/// does not survive. Every size is blown up to the same display box with
/// nearest-neighbour scaling, so what you see is the real pixel grid.
func renderThumbnailStrip(_ concepts: [Concept], title: String,
                          sizes: [CGFloat] = [16, 32, 64, 128],
                          backgrounds: [Background] = [.neutral], to url: URL) {
    let box: CGFloat = 120
    let gap: CGFloat = 20, pad: CGFloat = 40, labelW: CGFloat = 230
    let rowH = box + gap
    let w = pad * 2 + labelW + CGFloat(sizes.count) * (box + gap)
    let h = pad * 2 + CGFloat(concepts.count) * rowH + 70
    let ctx = makeContext(Int(w), Int(h))
    ctx.setFillColor(sheetBackdrop)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    drawText(ctx, title, at: CGPoint(x: pad, y: h - 50), size: 22, weight: .semibold, color: .white)

    var x = pad + labelW
    for s in sizes {
        drawText(ctx, "\(Int(s)) pt", at: CGPoint(x: x, y: h - 82), size: 15,
                 weight: .regular, color: NSColor(white: 1, alpha: 0.45), centeredIn: box)
        x += box + gap
    }

    for (i, concept) in concepts.enumerated() {
        let y = h - 100 - CGFloat(i + 1) * rowH + gap / 2
        drawText(ctx, concept.title, at: CGPoint(x: pad, y: y + box / 2 - 9), size: 17,
                 weight: .regular, color: NSColor(white: 1, alpha: 0.78))
        var x = pad + labelW
        for s in sizes {
            let icon = renderIcon(concept, size: s, background: backgrounds[i % backgrounds.count])
            ctx.interpolationQuality = .none    // show the real pixels, not a smoothed lie
            ctx.draw(icon, in: CGRect(x: x, y: y, width: box, height: box))
            ctx.interpolationQuality = .high
            x += box + gap
        }
    }
    writePNG(ctx.makeImage()!, to: url)
}

func prepareOutputDirectory() -> URL {
    let out = URL(fileURLWithPath: "Tools/out", isDirectory: true)
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    return out
}

// MARK: - Materials
//
// A flat glyph on a gradient reads as a wireframe, not as an object. Everything
// below exists so the icon can be *painted* instead: surfaces that catch light,
// edges that turn away from it, and shadows that put one thing in front of
// another. It is still rendered by code, but the output is raster artwork rather
// than a vector mark — the mark can be traced back out of it once it is right.

func rgba(_ hex: UInt32, _ alpha: CGFloat) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func circlePath(_ c: CGPoint, _ r: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    let locs = locations ?? (0..<colors.count).map { CGFloat($0) / CGFloat(max(colors.count - 1, 1)) }
    return CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locs)!
}

/// Fills a shape with a linear gradient. `from`/`to` are absolute points, so a
/// surface can be lit from a consistent direction across the whole composition.
func fillLinear(_ ctx: CGContext, _ path: CGPath, _ colors: [CGColor],
                from: CGPoint, to: CGPoint, locations: [CGFloat]? = nil) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(gradient(colors, locations), start: from, end: to,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

/// Fills a shape with a radial gradient. Offsetting `focus` from `center` is what
/// turns a disc into a sphere: the highlight sits where the light actually is.
func fillRadial(_ ctx: CGContext, _ path: CGPath, _ colors: [CGColor],
                center: CGPoint, radius: CGFloat,
                focus: CGPoint? = nil, focusRadius: CGFloat = 0,
                locations: [CGFloat]? = nil) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawRadialGradient(gradient(colors, locations),
                           startCenter: focus ?? center, startRadius: focusRadius,
                           endCenter: center, endRadius: radius,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func withShadow(_ ctx: CGContext, dx: CGFloat, dy: CGFloat, blur: CGFloat,
                _ color: CGColor, _ body: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: dx, height: dy), blur: blur, color: color)
    body()
    ctx.restoreGState()
}

/// A shadow cast *into* a shape, so a face looks recessed behind its bezel.
/// Drawn as a dark ring fading inward from the rim rather than as a real inner
/// shadow, which Core Graphics does not have.
func innerShade(_ ctx: CGContext, _ path: CGPath, center: CGPoint, radius: CGFloat,
                _ color: CGColor, depth: CGFloat = 0.22) {
    fillRadial(ctx, path, [rgba(0x000000, 0), color],
               center: center, radius: radius, focusRadius: radius * (1 - depth))
}

/// The bright sliver along the edge that faces the light. Two per object is
/// usually one too many; one is what stops it looking printed on.
func rimLight(_ ctx: CGContext, _ path: CGPath, width: CGFloat, alpha: CGFloat,
              from: CGPoint, to: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.addPath(path)
    ctx.setLineWidth(width * 2)          // half is clipped away, leaving a crisp inner edge
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(gradient([ink(alpha), ink(0)]), start: from, end: to, options: [])
    ctx.restoreGState()
}

/// The counterpart to `rimLight`: the edge turning away from the key light.
/// On a warm background a brass object has nothing to separate from, and this is
/// what puts a line back between them without drawing an outline.
func edgeShade(_ ctx: CGContext, _ path: CGPath, width: CGFloat, alpha: CGFloat,
               from: CGPoint, to: CGPoint, color: CGColor = rgba(0x000000, 1)) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.addPath(path)
    ctx.setLineWidth(width * 2)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(gradient([color.copy(alpha: 0)!, color.copy(alpha: alpha)!]),
                           start: from, end: to, options: [])
    ctx.restoreGState()
}

/// A soft pool of shade on the background behind an object, so it sits in the
/// scene instead of being pasted onto it.
///
/// The object's own area is clipped away first and only its shadow is allowed to
/// land — dimming the alpha instead would take the shadow down with it, since
/// Core Graphics composites the two together.
func ambientHalo(_ ctx: CGContext, _ path: CGPath, in rect: CGRect,
                 offsetY: CGFloat, blur: CGFloat, _ color: CGColor) {
    ctx.saveGState()
    let mask = CGMutablePath()
    mask.addRect(rect)
    mask.addPath(path)
    ctx.addPath(mask)
    ctx.clip(using: .evenOdd)
    ctx.setShadow(offset: CGSize(width: 0, height: offsetY), blur: blur, color: color)
    ctx.setFillColor(rgba(0x000000, 1))
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()
}
