#!/usr/bin/env swift
//
//  RenderAppIcon.swift
//  Renders the chosen icon — "Settled Ripple" — into the asset catalog, and
//  emits matching SVG layers for the Icon Composer round-trip.
//
//  Run with:  swift Tools/RenderAppIcon.swift      (or: make icon)
//
//  The geometry below is the single source of truth. Both outputs are generated
//  from it, so the raster icon and the vector layers cannot drift apart.
//
//  Concept: a dot at rest with two rings around it, spaced so the gaps *shrink*
//  outward. A ripple that spread, slowed, and stopped spreading — time expanding
//  from a fixed point and then not expanding any more. Not a clock, not a timer.
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - Geometry, on a 1024 canvas

let canvas: CGFloat = 1024
let cornerRatio: CGFloat = 0.2237      // Apple's app-icon corner radius

struct Ring { let radius: CGFloat; let stroke: CGFloat; let opacity: CGFloat }

let outerRing = Ring(radius: 366, stroke: 26, opacity: 0.55)
let innerRing = Ring(radius: 250, stroke: 30, opacity: 0.78)
let dotRadius: CGFloat = 128

// The deceleration, stated as arithmetic so it can be checked rather than
// eyeballed: each successive gap between forms is smaller than the last.
let gapDotToInner = (innerRing.radius - innerRing.stroke / 2) - dotRadius            // 107
let gapInnerToOuter = (outerRing.radius - outerRing.stroke / 2)
                    - (innerRing.radius + innerRing.stroke / 2)                      // 88

let bgTop = CGColor(srgbRed: 0.34, green: 0.38, blue: 0.44, alpha: 1)
let bgBottom = CGColor(srgbRed: 0.15, green: 0.17, blue: 0.21, alpha: 1)

func ink(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

/// Superellipse approximation of the continuous-curvature squircle. Apple's own
/// canvas is not a plain rounded rect, and `CGPath(roundedRect:)` would show it.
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

// MARK: - Raster

/// Every size is drawn from scratch rather than downscaled from one 1024 render.
/// For geometry made of circles and strokes, per-size rendering lands the edges
/// on pixel boundaries and keeps the 16pt version crisp.
func renderIcon(pixels: Int) -> CGImage {
    let s = CGFloat(pixels)
    let scale = s / canvas
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(true)
    let rect = CGRect(x: 0, y: 0, width: s, height: s)

    ctx.saveGState()
    ctx.addPath(squirclePath(in: rect))
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    ctx.drawLinearGradient(CGGradient(colorsSpace: space,
                                      colors: [bgTop, bgBottom] as CFArray,
                                      locations: [0, 1])!,
                           start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    // A faint sheen along the top edge, the way glass catches light.
    ctx.drawLinearGradient(CGGradient(colorsSpace: space,
                                      colors: [ink(0.15), ink(0)] as CFArray,
                                      locations: [0, 1])!,
                           start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.midY), options: [])
    ctx.restoreGState()

    let c = CGPoint(x: rect.midX, y: rect.midY)
    for ring in [outerRing, innerRing] {
        let r = ring.radius * scale
        ctx.setStrokeColor(ink(ring.opacity))
        ctx.setLineWidth(max(0.6, ring.stroke * scale))
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
    let dr = dotRadius * scale
    ctx.setFillColor(ink(1))
    ctx.fillEllipse(in: CGRect(x: c.x - dr, y: c.y - dr, width: 2 * dr, height: 2 * dr))

    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

// MARK: - Asset catalog

struct Slot { let size: Int; let scale: Int; var pixels: Int { size * scale } }

let slots = [16, 32, 128, 256, 512].flatMap { [Slot(size: $0, scale: 1), Slot(size: $0, scale: 2)] }

let assets = URL(fileURLWithPath: "Sources/Elapse/Resources/Assets.xcassets", isDirectory: true)
let appIcon = assets.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
try? FileManager.default.createDirectory(at: appIcon, withIntermediateDirectories: true)

let catalogContents = #"{"info":{"author":"xcode","version":1}}"#
try catalogContents.write(to: assets.appendingPathComponent("Contents.json"),
                          atomically: true, encoding: .utf8)

var images: [String] = []
for slot in slots {
    let name = "icon_\(slot.size)x\(slot.size)\(slot.scale == 2 ? "@2x" : "").png"
    writePNG(renderIcon(pixels: slot.pixels), to: appIcon.appendingPathComponent(name))
    images.append("""
        {"filename":"\(name)","idiom":"mac","scale":"\(slot.scale)x","size":"\(slot.size)x\(slot.size)"}
    """.trimmingCharacters(in: .whitespacesAndNewlines))
}
let iconContents = """
{
  "images" : [
    \(images.joined(separator: ",\n    "))
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
"""
try iconContents.write(to: appIcon.appendingPathComponent("Contents.json"),
                       atomically: true, encoding: .utf8)

// MARK: - Vector layers for Icon Composer
//
// Icon Composer takes SVG layers and synthesises the light, dark, clear and
// tinted variants — which a flat .icns cannot do. The schema of its `icon.json`
// is undocumented, so rather than guess at it, these layers are emitted for a
// one-time round trip through the app itself. See README.

let design = URL(fileURLWithPath: "Design/IconLayers", isDirectory: true)
try? FileManager.default.createDirectory(at: design, withIntermediateDirectories: true)

func svg(_ body: String) -> String {
    """
    <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
      \(body)
    </svg>

    """
}

func ringSVG(_ ring: Ring) -> String {
    "<circle cx=\"512\" cy=\"512\" r=\"\(Int(ring.radius))\" fill=\"none\" "
    + "stroke=\"#FFFFFF\" stroke-width=\"\(Int(ring.stroke))\" opacity=\"\(ring.opacity)\"/>"
}

try svg(ringSVG(outerRing)).write(to: design.appendingPathComponent("1-ring-outer.svg"),
                                  atomically: true, encoding: .utf8)
try svg(ringSVG(innerRing)).write(to: design.appendingPathComponent("2-ring-inner.svg"),
                                  atomically: true, encoding: .utf8)
try svg("<circle cx=\"512\" cy=\"512\" r=\"\(Int(dotRadius))\" fill=\"#FFFFFF\"/>")
    .write(to: design.appendingPathComponent("3-dot.svg"), atomically: true, encoding: .utf8)

// A monochrome mask for the menu bar. Not the app icon — the status bar wants a
// template image, and at 18pt the outer ring is dropped entirely.
try svg("<circle cx=\"512\" cy=\"512\" r=\"330\" fill=\"none\" stroke=\"#000000\" stroke-width=\"58\"/>"
      + "\n  <circle cx=\"512\" cy=\"512\" r=\"150\" fill=\"#000000\"/>")
    .write(to: design.appendingPathComponent("menubar-template.svg"),
           atomically: true, encoding: .utf8)

print("""
Icon rendered.
  \(slots.count) PNGs → Sources/Elapse/Resources/Assets.xcassets/AppIcon.appiconset/
  4 SVG layers      → Design/IconLayers/
Ring gaps: dot→inner \(Int(gapDotToInner))pt, inner→outer \(Int(gapInnerToOuter))pt \
(each smaller than the last — the ripple is running out of energy)
""")
