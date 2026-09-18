//
//  Regulator.swift
//  The Elapse icon subject: a Vienna-style regulator clock, painted.
//
//  Kept apart from the tools that render it so the exploration sheets and the
//  shipping asset catalog cannot drift into drawing two different clocks. The
//  geometry is `RegulatorStyle`; `RegulatorStyle.elapse` is the one that ships.
//
//  Everything is expressed as a fraction of the canvas, and `paintRegulator` is
//  handed the pixel size it is drawing at — not a nominal 1024 — so it can change
//  the composition outright when the size is too small to hold it.
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - Studio

/// Sunrise: amber through rose into violet, on the diagonal. Chosen knowing it is
/// the hardest backdrop for this clock — brass and cream are warm and light, and
/// a warm light background gives them nothing to separate from. The separation is
/// put back by rendering rather than by recolouring: a contact shadow, a pool of
/// shade behind the case, and a dark edge along the side facing away from the
/// light. See `ambientHalo` and `edgeShade`.
let elapseBackground = Background(name: "Sunrise",
                                  stops: [rgb(0xF3B93E), rgb(0xE2506B), rgb(0x7B2C93)],
                                  start: CGPoint(x: 0, y: 1), end: CGPoint(x: 1, y: 0))

let studio = elapseBackground

let castShadow = rgba(0x3A0A2E, 0.55)

/// A metal, described as the tones a curved surface passes through between the
/// highlight and the side facing away from the light. Brass looked plastic when
/// it was a plain two-stop ramp: real metal reflects its surroundings, so it
/// darkens, brightens again along the far rim, and only then falls into shadow.
struct Metal {
    let highlight, light, mid, dark, shade: CGColor
    /// The colour bouncing back into the shaded side from whatever is behind it.
    let bounce: CGColor

    static let brass = Metal(highlight: rgb(0xFFF6D8), light: rgb(0xF7D27E),
                             mid: rgb(0xD9A03A), dark: rgb(0x9A6415),
                             shade: rgb(0x5E3A06), bounce: rgb(0xFFD98A))
    static let graphite = Metal(highlight: rgb(0xE8EBF4), light: rgb(0x9AA2B8),
                                mid: rgb(0x4E5568), dark: rgb(0x2B3040),
                                shade: rgb(0x171A24), bounce: rgb(0x8E7BD8))
}

enum Dial {
    static let paper     = rgb(0xFFFAF0)
    static let paperEdge = rgb(0xE6D8BE)
    static let mark      = rgb(0x3A2A12)
}

// MARK: - Parts

/// A ramp across a curved metal surface, lit from the upper left. The extra stop
/// near the middle is the banding that separates metal from plastic.
func metalRamp(_ m: Metal) -> ([CGColor], [CGFloat]) {
    ([m.highlight, m.light, m.mid, m.dark, m.shade], [0, 0.22, 0.52, 0.84, 1])
}

/// A metal sphere: highlight offset toward the light, a dark terminator, and a
/// bounce along the rim that faces away — without which it reads as a flat disc
/// with a gradient painted on.
func drawBob(_ ctx: CGContext, center c: CGPoint, radius r: CGFloat, _ m: Metal = .brass) {
    let body = circlePath(c, r)
    withShadow(ctx, dx: r * 0.18, dy: -r * 0.32, blur: r * 0.66, castShadow) {
        ctx.addPath(body)
        ctx.setFillColor(m.mid)
        ctx.fillPath()
    }
    let focus = CGPoint(x: c.x - r * 0.40, y: c.y + r * 0.42)
    let (colors, locations) = metalRamp(m)
    fillRadial(ctx, body, colors, center: c, radius: r * 1.04,
               focus: focus, focusRadius: r * 0.05, locations: locations)
    fillRadial(ctx, body, [m.bounce.copy(alpha: 0)!, m.bounce.copy(alpha: 0.62)!],
               center: CGPoint(x: c.x + r * 0.44, y: c.y - r * 0.48), radius: r * 0.80,
               focusRadius: r * 0.28)
    rimLight(ctx, body, width: r * 0.05, alpha: 0.9,
             from: CGPoint(x: c.x - r, y: c.y + r), to: c)
    fillRadial(ctx, circlePath(focus, r * 0.28), [ink(0.95), ink(0)],
               center: focus, radius: r * 0.28)
}

func drawRod(_ ctx: CGContext, from a: CGPoint, to b: CGPoint, width w: CGFloat,
             _ m: Metal = .brass) {
    let dx = b.x - a.x, dy = b.y - a.y
    let len = max(hypot(dx, dy), 1e-6)
    let nx = -dy / len * w / 2, ny = dx / len * w / 2
    let path = CGMutablePath()
    path.move(to: CGPoint(x: a.x + nx, y: a.y + ny))
    path.addLine(to: CGPoint(x: b.x + nx, y: b.y + ny))
    path.addLine(to: CGPoint(x: b.x - nx, y: b.y - ny))
    path.addLine(to: CGPoint(x: a.x - nx, y: a.y - ny))
    path.closeSubpath()
    withShadow(ctx, dx: w * 0.7, dy: -w * 0.9, blur: w * 1.8, castShadow) {
        ctx.addPath(path)
        ctx.setFillColor(m.mid)
        ctx.fillPath()
    }
    fillLinear(ctx, path, [m.highlight, m.light, m.mid, m.dark],
               from: CGPoint(x: a.x + nx * 2.2, y: a.y + ny * 2.2),
               to: CGPoint(x: a.x - nx * 2.2, y: a.y - ny * 2.2),
               locations: [0, 0.26, 0.62, 1])
}

/// Bezel, recessed paper dial, markers, hands, and a sheen across the glass.
func drawClockFace(_ ctx: CGContext, center c: CGPoint, radius R: CGFloat,
                   hours: CGFloat, minutes: CGFloat, _ m: Metal = .brass,
                   markerScale: CGFloat = 1, reduced: Bool = false) {
    let bezel = circlePath(c, R)
    // At 16 pt a bezel of 17% of the radius is under a pixel wide and the icon
    // becomes a pale disc. The small crop trades dial area for a ring that reads.
    let faceR = R * (reduced ? 0.735 : 0.830)

    withShadow(ctx, dx: R * 0.10, dy: -R * 0.18, blur: R * 0.36, castShadow) {
        ctx.addPath(bezel)
        ctx.setFillColor(m.mid)
        ctx.fillPath()
    }
    let (colors, locations) = metalRamp(m)
    fillLinear(ctx, bezel, colors,
               from: CGPoint(x: c.x - R * 0.9, y: c.y + R * 0.9),
               to: CGPoint(x: c.x + R * 0.8, y: c.y - R * 0.8), locations: locations)
    rimLight(ctx, bezel, width: R * 0.024, alpha: 0.92,
             from: CGPoint(x: c.x - R, y: c.y + R), to: c)
    edgeShade(ctx, bezel, width: R * 0.030, alpha: 0.38,
              from: c, to: CGPoint(x: c.x + R, y: c.y - R), color: rgba(0x4A1024, 1))

    let face = circlePath(c, faceR)
    fillRadial(ctx, face, [Dial.paper, Dial.paper, Dial.paperEdge],
               center: c, radius: faceR,
               focus: CGPoint(x: c.x - faceR * 0.30, y: c.y + faceR * 0.30),
               locations: [0, 0.55, 1])
    if !reduced {
        innerShade(ctx, face, center: c, radius: faceR, rgba(0x6B4A18, 0.45), depth: 0.28)
    }

    // Markers: four long, the rest short. Below 32 pt the eight short ones are
    // sub-pixel and only muddy the dial, so only the quarters survive — heavier,
    // to hold their own against the rounding.
    for i in 0..<12 {
        let long = i % 3 == 0
        if reduced && !long { continue }
        let a = .pi / 2 - CGFloat(i) * .pi / 6
        let outer = faceR * 0.90
        let inner = faceR * (long ? 0.68 : 0.78)
        ctx.setStrokeColor(Dial.mark.copy(alpha: long ? 0.95 : 0.42)!)
        let weight: CGFloat = reduced ? 0.155 : (long ? 0.095 : 0.050)
        strokeLine(ctx,
                   CGPoint(x: c.x + inner * cos(a), y: c.y + inner * sin(a)),
                   CGPoint(x: c.x + outer * cos(a), y: c.y + outer * sin(a)),
                   width: faceR * weight * markerScale)
    }

    let minuteAngle = .pi / 2 - minutes * .pi / 30
    let hourAngle = .pi / 2 - hours * .pi / 6 - minutes * .pi / 360
    ctx.setFillColor(Dial.mark)
    let handWeight: CGFloat = reduced ? 1.55 : 1
    for (angle, length, width) in [(hourAngle, faceR * 0.50, faceR * 0.125 * markerScale * handWeight),
                                   (minuteAngle, faceR * 0.78, faceR * 0.080 * markerScale * handWeight)] {
        let tip = CGPoint(x: c.x + length * cos(angle), y: c.y + length * sin(angle))
        let tail = CGPoint(x: c.x - length * 0.18 * cos(angle),
                           y: c.y - length * 0.18 * sin(angle))
        withShadow(ctx, dx: faceR * 0.03, dy: -faceR * 0.04, blur: faceR * 0.09,
                   rgba(0x3A2A12, 0.35)) {
            fillTapered(ctx, [tail, tip], from: width, to: width * 0.52)
        }
    }
    ctx.setFillColor(m.dark)
    fillDot(ctx, at: c, radius: faceR * 0.080)
    ctx.setFillColor(m.highlight)
    fillDot(ctx, at: c, radius: faceR * 0.034)

    // Glass: one broad diagonal sheen across the upper left, plus a hard edge
    // where the pane meets the bezel. Both are sub-pixel decoration when small.
    guard !reduced else { return }
    ctx.saveGState()
    ctx.addPath(face)
    ctx.clip()
    let sheen = CGMutablePath()
    sheen.addEllipse(in: CGRect(x: c.x - R * 1.55, y: c.y + R * 0.08,
                                width: R * 2.15, height: R * 1.55))
    fillLinear(ctx, sheen, [ink(0.46), ink(0.02)],
               from: CGPoint(x: c.x - R * 0.6, y: c.y + R),
               to: CGPoint(x: c.x + R * 0.2, y: c.y))
    ctx.restoreGState()
    ctx.setStrokeColor(rgba(0xFFFFFF, 0.30))
    strokeArc(ctx, center: c, radius: faceR, from: deg(120), to: deg(200), width: R * 0.018)
}

// MARK: - The regulator, as parameters

/// Everything that distinguishes one regulator from another. Fractions of the
/// canvas throughout, so a style renders identically at 16 pt and at 1024 pt.
struct RegulatorStyle {
    var slug: String
    var title: String
    var blurb: String

    var caseRect: CGRect            // unit fractions of the canvas
    var caseCorner: CGFloat
    var arched = false              // a domed hood, the way a Vienna regulator is built
    var openFrame = false           // a frame with the background showing through

    var faceCenterY: CGFloat
    var faceRadius: CGFloat

    var windowRect: CGRect
    var windowCorner: CGFloat

    var pivotY: CGFloat
    var rodLength: CGFloat
    var swingDegrees: CGFloat
    var bobRadius: CGFloat

    /// The dark of the room behind the pendulum. Tied to the palette rather than
    /// fixed, or it fights whatever the background turns out to be.
    var windowFill: [CGColor] = [rgb(0x2A1A50), rgb(0x1A0F35)]
    var caseMetal: Metal = .brass
    /// The pendulum is always the warm metal: it is the one part that has to read
    /// against the dark of the window whatever the case is made of.
    var movementMetal: Metal = .brass
    var markerScale: CGFloat = 1
}

func scaled(_ r: CGRect, _ s: CGFloat) -> CGRect {
    CGRect(x: r.minX * s, y: r.minY * s, width: r.width * s, height: r.height * s)
}

/// A case outline: a rounded rectangle, or one whose top is a full semicircle.
func casePath(_ rect: CGRect, corner: CGFloat, arched: Bool) -> CGPath {
    guard arched else { return roundedPath(rect, corner) }
    let r = rect.width / 2
    let p = CGMutablePath()
    p.move(to: CGPoint(x: rect.minX, y: rect.maxY - r))
    p.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - r), radius: r,
             startAngle: .pi, endAngle: 0, clockwise: true)
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + corner))
    p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
             tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: corner)
    p.addLine(to: CGPoint(x: rect.minX + corner, y: rect.minY))
    p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
             tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: corner)
    p.closeSubpath()
    return p
}

/// Below 32 pt the regulator stops being a miniature of itself. A case, a glazed
/// window, a dial and a bob is four objects competing for sixteen pixels, and the
/// result is a brass smudge with a white dot in it. So the small sizes are not a
/// shrunken icon but a different crop of the same clock: the dial, large enough
/// to be a dial, with the bob still swinging below it.
///
/// Identity survives because the ingredients do not change — brass bezel, paper
/// face, brass bob, same violet. Only the framing does. macOS never shows 16 pt
/// and 512 pt side by side.
func paintRegulatorSmall(_ ctx: CGContext, _ s: CGFloat, _ style: RegulatorStyle) {
    let pivot = CGPoint(x: 0.500 * s, y: 0.575 * s)
    let rodLength = 0.345 * s
    let swing = deg(-90 + 22)
    let bob = CGPoint(x: pivot.x + rodLength * cos(swing), y: pivot.y + rodLength * sin(swing))
    drawRod(ctx, from: pivot, to: bob, width: 0.042 * s, style.movementMetal)
    drawBob(ctx, center: bob, radius: 0.113 * s, style.movementMetal)
    drawClockFace(ctx, center: pivot, radius: 0.330 * s, hours: 10, minutes: 9,
                  style.caseMetal, markerScale: 1, reduced: true)
}

func paintRegulator(_ ctx: CGContext, _ s: CGFloat, _ style: RegulatorStyle) {
    // `s` is the pixel size being rendered, not a nominal canvas: every size is
    // drawn from scratch, so the composition itself can change when there are no
    // pixels left to carry it.
    if s <= 32 { return paintRegulatorSmall(ctx, s, style) }
    let caseRect = scaled(style.caseRect, s)
    let body = casePath(caseRect, corner: style.caseCorner * s, arched: style.arched)
    let windowRect = scaled(style.windowRect, s)
    let window = roundedPath(windowRect, style.windowCorner * s)
    let m = style.caseMetal
    let (colors, locations) = metalRamp(m)

    // Case. The halo goes down first: it is the background darkening around the
    // object, so it has to be under everything the object is made of.
    ambientHalo(ctx, body, in: CGRect(x: 0, y: 0, width: s, height: s),
                offsetY: -0.022 * s, blur: 0.115 * s, rgba(0x3A0A2E, 0.50))
    withShadow(ctx, dx: 0.022 * s, dy: -0.036 * s, blur: 0.075 * s, castShadow) {
        ctx.addPath(body)
        if style.openFrame {
            ctx.addPath(window)
            ctx.fillPath(using: .evenOdd)
        } else {
            ctx.fillPath()
        }
    }
    ctx.saveGState()
    if style.openFrame {
        let cut = CGMutablePath()
        cut.addPath(body)
        cut.addPath(window)
        ctx.addPath(cut)
        ctx.clip(using: .evenOdd)
    } else {
        ctx.addPath(body)
        ctx.clip()
    }
    fillLinear(ctx, body, colors,
               from: CGPoint(x: caseRect.minX, y: caseRect.maxY),
               to: CGPoint(x: caseRect.maxX, y: caseRect.minY), locations: locations)
    ctx.restoreGState()
    rimLight(ctx, body, width: 0.0065 * s, alpha: 0.80,
             from: CGPoint(x: caseRect.minX, y: caseRect.maxY), to: caseRect.origin)
    edgeShade(ctx, body, width: 0.009 * s, alpha: 0.42,
              from: CGPoint(x: caseRect.midX, y: caseRect.midY),
              to: CGPoint(x: caseRect.maxX, y: caseRect.minY), color: rgba(0x4A1024, 1))

    // The window: a recess in a solid case, an opening in an open frame.
    if !style.openFrame {
        fillLinear(ctx, window, style.windowFill,
                   from: CGPoint(x: windowRect.minX, y: windowRect.maxY),
                   to: CGPoint(x: windowRect.maxX, y: windowRect.minY))
    }

    // The movement, clipped to the window so the rod disappears behind the case.
    ctx.saveGState()
    ctx.addPath(window)
    ctx.clip()
    let pivot = CGPoint(x: caseRect.midX, y: style.pivotY * s)
    let rodLength = style.rodLength * s
    let swing = deg(-90 + style.swingDegrees)
    let bob = CGPoint(x: pivot.x + rodLength * cos(swing), y: pivot.y + rodLength * sin(swing))
    let mm = style.movementMetal
    drawRod(ctx, from: pivot, to: bob, width: 0.024 * s, mm)
    drawBob(ctx, center: bob, radius: style.bobRadius * s, mm)
    ctx.restoreGState()

    if !style.openFrame {
        innerShade(ctx, window, center: CGPoint(x: windowRect.midX, y: windowRect.midY),
                   radius: windowRect.height * 0.62, rgba(0x0C0520, 0.80), depth: 0.40)
        // Glass over the window: one diagonal, so it is obviously covered.
        ctx.saveGState()
        ctx.addPath(window)
        ctx.clip()
        let pane = CGMutablePath()
        pane.move(to: CGPoint(x: windowRect.minX, y: windowRect.maxY - windowRect.height * 0.30))
        pane.addLine(to: CGPoint(x: windowRect.minX + windowRect.width * 0.62, y: windowRect.maxY))
        pane.addLine(to: CGPoint(x: windowRect.minX + windowRect.width * 0.30, y: windowRect.maxY))
        pane.addLine(to: CGPoint(x: windowRect.minX, y: windowRect.maxY - windowRect.height * 0.62))
        pane.closeSubpath()
        ctx.addPath(pane)
        ctx.setFillColor(ink(0.13))
        ctx.fillPath()
        ctx.restoreGState()
    }

    drawClockFace(ctx, center: CGPoint(x: caseRect.midX, y: style.faceCenterY * s),
                  radius: style.faceRadius * s, hours: 10, minutes: 9, m,
                  markerScale: style.markerScale)
}

// MARK: - The clock that ships

/// Variant C: the domed hood of a Vienna regulator. Chosen over the plain
/// rounded-rect cases because it is the only silhouette in the set that is not
/// just a rectangle — at a glance in the Dock, the dome is what identifies it.
let elapseRegulator = RegulatorStyle(
    slug: "elapse", title: "Elapse", blurb: "Vienna regulator, domed hood",
    caseRect: CGRect(x: 0.255, y: 0.115, width: 0.490, height: 0.790), caseCorner: 0.090,
    arched: true,
    faceCenterY: 0.660, faceRadius: 0.200,
    windowRect: CGRect(x: 0.330, y: 0.165, width: 0.340, height: 0.300), windowCorner: 0.115,
    pivotY: 0.650, rodLength: 0.310, swingDegrees: 19, bobRadius: 0.066,
    windowFill: [rgb(0x5A1440), rgb(0x2C0722)])
