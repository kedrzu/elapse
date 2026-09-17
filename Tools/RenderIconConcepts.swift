#!/usr/bin/env swift
//
//  RenderIconConcepts.swift
//  Renders the candidate Elapse app-icon concepts as PNGs so they can be compared
//  visually before one is taken through Icon Composer.
//
//  Run with:  swift Tools/RenderIconConcepts.swift      (or: make icons)
//  Output:    Tools/out/
//
//  This is a design-exploration tool, not part of the shipping app. The canvas
//  here is a superellipse approximation of Apple's squircle — close enough to
//  judge a composition, but the production icon gets its canvas from Icon
//  Composer rather than from this file.
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - Canvas geometry

/// Apple's app-icon corner radius is ~22.37% of the side length.
let cornerRatio: CGFloat = 0.2237
/// Artwork should stay inside this radius from the centre so nothing clips at
/// the corners or crowds the edge.
let safeRatio: CGFloat = 0.402

/// Superellipse approximation of the continuous-curvature squircle.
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

// MARK: - Palette
//
// Every concept shares one neutral background so the comparison is about form,
// not colour. Colour comes later, once a shape is chosen.

let bgTop    = CGColor(srgbRed: 0.30, green: 0.34, blue: 0.40, alpha: 1)
let bgBottom = CGColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1)

func ink(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

func drawBackground(_ ctx: CGContext, _ rect: CGRect) {
    ctx.saveGState()
    ctx.addPath(squirclePath(in: rect))
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let gradient = CGGradient(colorsSpace: space, colors: [bgTop, bgBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.minY),
                           options: [])
    // A faint top-edge sheen, the way glass catches light.
    let sheen = CGGradient(colorsSpace: space,
                           colors: [ink(0.14), ink(0.0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen,
                           start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.midY),
                           options: [])
    ctx.restoreGState()
}

// MARK: - Concepts

struct Concept {
    let slug: String
    let title: String
    let blurb: String
    let draw: (CGContext, CGFloat) -> Void
}

/// 1. Settled ripple — rings whose gaps shrink outward, so the ripple visibly
///    runs out of energy instead of spreading forever.
func drawSettledRipple(_ ctx: CGContext, _ s: CGFloat) {
    let c = CGPoint(x: s / 2, y: s / 2)
    func ring(_ r: CGFloat, _ w: CGFloat, _ a: CGFloat) {
        ctx.setStrokeColor(ink(a)); ctx.setLineWidth(w)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
    ring(0.357 * s, 0.025 * s, 0.50)
    ring(0.244 * s, 0.029 * s, 0.75)
    ctx.setFillColor(ink(1.0))
    let r = 0.125 * s
    ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
}

/// 2. Time arc — a ring most of the way round, the gap reading as "still going".
func drawTimeArc(_ ctx: CGContext, _ s: CGFloat) {
    let c = CGPoint(x: s / 2, y: s / 2)
    let r = 0.30 * s, w = 0.082 * s
    ctx.setLineCap(.round)
    ctx.setStrokeColor(ink(0.22)); ctx.setLineWidth(w)
    ctx.addArc(center: c, radius: r, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.strokePath()
    ctx.setStrokeColor(ink(1.0)); ctx.setLineWidth(w)
    ctx.addArc(center: c, radius: r, startAngle: .pi / 2, endAngle: .pi / 2 - 1.55 * .pi, clockwise: true)
    ctx.strokePath()
    ctx.setLineCap(.butt)
}

/// 3. Monogram D — the letter as a geometric form: a stem and a true semicircular
///    bowl, with an inner tick where a dial's hand would rest.
func drawMonogramD(_ ctx: CGContext, _ s: CGFloat) {
    let w = 0.105 * s
    let x0 = 0.355 * s
    let top = 0.760 * s, bottom = 0.240 * s
    let mid = (top + bottom) / 2
    let r = (top - bottom) / 2

    ctx.setStrokeColor(ink(1.0))
    ctx.setLineWidth(w)
    ctx.setLineCap(.round)

    // Stem.
    ctx.move(to: CGPoint(x: x0, y: bottom))
    ctx.addLine(to: CGPoint(x: x0, y: top))
    ctx.strokePath()

    // Bowl: a clean semicircle from the top of the stem to its foot.
    ctx.addArc(center: CGPoint(x: x0, y: mid), radius: r,
               startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    ctx.strokePath()

    // The tick: a short radial mark, the only hint of a dial.
    ctx.setStrokeColor(ink(0.40))
    ctx.setLineWidth(0.036 * s)
    ctx.move(to: CGPoint(x: x0 + 0.085 * s, y: mid))
    ctx.addLine(to: CGPoint(x: x0 + 0.205 * s, y: mid))
    ctx.strokePath()

    ctx.setLineCap(.butt)
}

/// 4. Meniscus — something that has settled to the bottom and come to rest.
func drawMeniscus(_ ctx: CGContext, _ s: CGFloat) {
    let c = CGPoint(x: s / 2, y: s / 2)
    let r = 0.325 * s
    let bowl = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
    ctx.setStrokeColor(ink(0.45)); ctx.setLineWidth(0.028 * s)
    ctx.strokeEllipse(in: bowl)
    // Filled lower portion with a concave surface, the way liquid wets glass.
    ctx.saveGState()
    ctx.addEllipse(in: bowl.insetBy(dx: 0.014 * s, dy: 0.014 * s))
    ctx.clip()
    let level = c.y - 0.055 * s
    let fill = CGMutablePath()
    fill.move(to: CGPoint(x: c.x - r, y: level))
    fill.addCurve(to: CGPoint(x: c.x + r, y: level),
                  control1: CGPoint(x: c.x - r * 0.45, y: level - 0.075 * s),
                  control2: CGPoint(x: c.x + r * 0.45, y: level - 0.075 * s))
    fill.addLine(to: CGPoint(x: c.x + r, y: c.y - r - 1))
    fill.addLine(to: CGPoint(x: c.x - r, y: c.y - r - 1))
    fill.closeSubpath()
    ctx.setFillColor(ink(1.0))
    ctx.addPath(fill)
    ctx.fillPath()
    ctx.restoreGState()
}

/// 5. Chair — the problem itself, stated plainly. The back is tilted and the
///    seat is a slab rather than a line: a vertical crossed by a horizontal
///    reads as the letter "h", a reclined back does not.
func drawChair(_ ctx: CGContext, _ s: CGFloat) {
    ctx.setFillColor(ink(1.0))

    let seatY = 0.455 * s
    let seatThickness = 0.070 * s
    let backFoot = CGPoint(x: 0.345 * s, y: seatY)
    let backHead = CGPoint(x: 0.268 * s, y: 0.800 * s)   // leans back ~11 degrees

    // Seat slab.
    let seat = CGPath(roundedRect: CGRect(x: 0.300 * s, y: seatY,
                                          width: 0.400 * s, height: seatThickness),
                      cornerWidth: seatThickness / 2, cornerHeight: seatThickness / 2,
                      transform: nil)
    ctx.addPath(seat)
    ctx.fillPath()

    // Reclined back.
    ctx.setStrokeColor(ink(1.0))
    ctx.setLineWidth(0.070 * s)
    ctx.setLineCap(.round)
    ctx.move(to: backFoot)
    ctx.addLine(to: backHead)
    ctx.strokePath()

    // Legs, slightly splayed so the silhouette sits rather than stands.
    ctx.setLineWidth(0.052 * s)
    ctx.move(to: CGPoint(x: 0.355 * s, y: seatY))
    ctx.addLine(to: CGPoint(x: 0.330 * s, y: 0.225 * s))
    ctx.move(to: CGPoint(x: 0.645 * s, y: seatY))
    ctx.addLine(to: CGPoint(x: 0.670 * s, y: 0.225 * s))
    ctx.strokePath()

    ctx.setLineCap(.butt)
}

/// 6. Stone in water — ripples seen at an angle, flattening into the distance.
func drawStoneInWater(_ ctx: CGContext, _ s: CGFloat) {
    let cx = s / 2, cy = 0.44 * s
    ctx.setLineWidth(0.024 * s)
    let rings: [(CGFloat, CGFloat, CGFloat)] = [(0.385, 0.115, 0.34), (0.275, 0.082, 0.55), (0.170, 0.051, 0.80)]
    for (rx, ry, a) in rings {
        ctx.setStrokeColor(ink(a))
        ctx.strokeEllipse(in: CGRect(x: cx - rx * s, y: cy - ry * s, width: 2 * rx * s, height: 2 * ry * s))
    }
    ctx.setFillColor(ink(1.0))
    let r = 0.072 * s
    ctx.fillEllipse(in: CGRect(x: cx - r, y: 0.655 * s - r, width: 2 * r, height: 2 * r))
}

/// 7. Two lenses — the hourglass idea without drawing an hourglass: the lower
///    form is full, the upper one is not.
func drawLenses(_ ctx: CGContext, _ s: CGFloat) {
    func lens(_ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: s / 2 - w, y: cy))
        p.addQuadCurve(to: CGPoint(x: s / 2 + w, y: cy), control: CGPoint(x: s / 2, y: cy + h))
        p.addQuadCurve(to: CGPoint(x: s / 2 - w, y: cy), control: CGPoint(x: s / 2, y: cy - h))
        p.closeSubpath()
        return p
    }
    ctx.setStrokeColor(ink(0.42)); ctx.setLineWidth(0.030 * s)
    ctx.addPath(lens(0.635 * s, 0.245 * s, 0.230 * s))
    ctx.strokePath()
    ctx.setFillColor(ink(1.0))
    ctx.addPath(lens(0.365 * s, 0.245 * s, 0.230 * s))
    ctx.fillPath()
}

/// 8. Slowing pulse — activity that decays into a flat line. The most literal
///    statement of "you have been at this a while".
func drawSlowingPulse(_ ctx: CGContext, _ s: CGFloat) {
    ctx.setStrokeColor(ink(1.0))
    ctx.setLineWidth(0.062 * s)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let y = s / 2
    let x0 = 0.185 * s, x1 = 0.815 * s
    ctx.move(to: CGPoint(x: x0, y: y))
    let peaks: [(CGFloat, CGFloat)] = [(0.30, 0.185), (0.42, -0.140), (0.535, 0.098), (0.635, -0.058), (0.720, 0.026)]
    for (fx, fy) in peaks {
        ctx.addLine(to: CGPoint(x: fx * s, y: y + fy * s))
    }
    ctx.addLine(to: CGPoint(x: x1, y: y))
    ctx.strokePath()
    ctx.setLineCap(.butt); ctx.setLineJoin(.miter)
}

let concepts: [Concept] = [
    Concept(slug: "01-settled-ripple", title: "Settled Ripple",
            blurb: "gaps shrink outward — a ripple losing energy", draw: drawSettledRipple),
    Concept(slug: "02-time-arc", title: "Time Arc",
            blurb: "a ring nearly closed, still going", draw: drawTimeArc),
    Concept(slug: "03-monogram-d", title: "Monogram D",
            blurb: "the letter as form, with a dial's tick", draw: drawMonogramD),
    Concept(slug: "04-meniscus", title: "Meniscus",
            blurb: "something settled, come to rest", draw: drawMeniscus),
    Concept(slug: "05-chair", title: "Chair",
            blurb: "the problem, stated plainly", draw: drawChair),
    Concept(slug: "06-stone-in-water", title: "Stone in Water",
            blurb: "ripples flattening into the distance", draw: drawStoneInWater),
    Concept(slug: "07-two-lenses", title: "Two Lenses",
            blurb: "an hourglass without an hourglass", draw: drawLenses),
    Concept(slug: "08-slowing-pulse", title: "Slowing Pulse",
            blurb: "activity decaying into a flat line", draw: drawSlowingPulse),
]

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
/// circles and strokes, per-size rendering keeps edges on pixel boundaries and
/// the 16pt version legible.
func renderIcon(_ concept: Concept, size: CGFloat) -> CGImage {
    let px = Int(size)
    let ctx = makeContext(px, px)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    drawBackground(ctx, rect)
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

func renderContactSheet(_ url: URL) {
    let cols = 4, rows = 2
    let tile: CGFloat = 340, gap: CGFloat = 34, pad: CGFloat = 46
    let captionH: CGFloat = 74
    let w = pad * 2 + CGFloat(cols) * tile + CGFloat(cols - 1) * gap
    let h = pad * 2 + CGFloat(rows) * (tile + captionH) + CGFloat(rows - 1) * gap + 78
    let ctx = makeContext(Int(w), Int(h))
    ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.10, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    drawText(ctx, "Elapse — icon concepts", at: CGPoint(x: pad, y: h - 62), size: 30,
             weight: .semibold, color: .white)

    for (i, concept) in concepts.enumerated() {
        let col = i % cols, row = i / cols
        let x = pad + CGFloat(col) * (tile + gap)
        let y = h - 96 - CGFloat(row + 1) * (tile + captionH) - CGFloat(row) * gap
        let icon = renderIcon(concept, size: 1024)
        ctx.draw(icon, in: CGRect(x: x, y: y + captionH, width: tile, height: tile))
        drawText(ctx, concept.title, at: CGPoint(x: x, y: y + 40), size: 21,
                 weight: .medium, color: .white, centeredIn: tile)
        drawText(ctx, concept.blurb, at: CGPoint(x: x, y: y + 14), size: 15,
                 weight: .regular, color: NSColor(white: 1, alpha: 0.5), centeredIn: tile)
    }
    writePNG(ctx.makeImage()!, to: url)
}

/// The size that kills icons: a Finder list row. If it does not survive 16pt,
/// it does not survive. Every size is blown up to the same display box with
/// nearest-neighbour scaling, so what you see is the real pixel grid.
func renderThumbnailStrip(_ url: URL) {
    let sizes: [CGFloat] = [16, 32, 64, 128]
    let box: CGFloat = 150
    let gap: CGFloat = 22, pad: CGFloat = 40, labelW: CGFloat = 200
    let rowH = box + gap
    let w = pad * 2 + labelW + CGFloat(sizes.count) * (box + gap)
    let h = pad * 2 + CGFloat(concepts.count) * rowH + 70
    let ctx = makeContext(Int(w), Int(h))
    ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.10, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    drawText(ctx, "Legibility at small sizes — rendered at 16 / 32 / 64 / 128 pt, shown at equal size",
             at: CGPoint(x: pad, y: h - 50), size: 22, weight: .semibold, color: .white)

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
            let icon = renderIcon(concept, size: s)
            ctx.interpolationQuality = .none    // show the real pixels, not a smoothed lie
            ctx.draw(icon, in: CGRect(x: x, y: y, width: box, height: box))
            ctx.interpolationQuality = .high
            x += box + gap
        }
    }
    writePNG(ctx.makeImage()!, to: url)
}

// MARK: - Main

let out = URL(fileURLWithPath: "Tools/out", isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

for concept in concepts {
    writePNG(renderIcon(concept, size: 1024), to: out.appendingPathComponent("\(concept.slug).png"))
}
renderContactSheet(out.appendingPathComponent("contact-sheet.png"))
renderThumbnailStrip(out.appendingPathComponent("thumbnails.png"))
print("Rendered \(concepts.count) concepts + 2 sheets into Tools/out/")
