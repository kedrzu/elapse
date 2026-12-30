//
//  RenderDMGBackground.swift
//  Draws the picture behind the icons in Elapse.dmg's window.
//
//  Run with:  make dmg-background   → packaging/dmg-background.tiff (1x and 2x)
//
//  Dusk, as in the README's shots, with an arrow from Elapse to Applications.
//  Finder writes the icons' names over it, in black or in white: which one is
//  not documented, and reports differ. Both reach 4.5:1 only on a luminance
//  between 0.175 and 0.183, so the names sit on a flat band of that luminance
//  (0x7F7086: 4.56:1 under black, 4.60:1 under white).
//
//  The window and the icon positions are packaging/dmg.py's.
//

import AppKit
import Foundation

private let window = CGSize(width: 600, height: 400)
private let iconY: CGFloat = 190

private struct Stop {
    let y: CGFloat
    let hex: UInt32
}

/// From the top. The two equal stops are the band under the names of 128 pt icons.
private let dusk = [
    Stop(y: 0, hex: 0x1E2430),
    Stop(y: 150, hex: 0x4A4766),
    Stop(y: 244, hex: 0x7F7086),
    Stop(y: 300, hex: 0x7F7086),
    Stop(y: 400, hex: 0x9A625F),
]

private func render(scale: CGFloat) -> CGImage {
    let context = makeContext(Int(window.width * scale), Int(window.height * scale))
    context.scaleBy(x: scale, y: scale)

    context.drawLinearGradient(
        gradient(dusk.map { rgb($0.hex) }, dusk.map { $0.y / window.height }),
        start: CGPoint(x: 0, y: window.height), end: .zero, options: [])

    let y = window.height - iconY
    context.setStrokeColor(ink(0.75))
    context.setLineWidth(4)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.move(to: CGPoint(x: 268, y: y))
    context.addLine(to: CGPoint(x: 332, y: y))
    context.move(to: CGPoint(x: 316, y: y + 16))
    context.addLine(to: CGPoint(x: 332, y: y))
    context.addLine(to: CGPoint(x: 316, y: y - 16))
    context.strokePath()

    drawText(context, "Drag Elapse to Applications", at: CGPoint(x: 0, y: window.height - 72), size: 20,
             weight: .semibold, color: .white, centeredIn: window.width)

    return context.makeImage()!
}

@main
enum RenderDMGBackground {
    static func main() throws {
        let representations = [CGFloat(1), 2].map { scale -> NSBitmapImageRep in
            let representation = NSBitmapImageRep(cgImage: render(scale: scale))
            // In points, so that Finder takes the second picture for the Retina one.
            representation.size = window
            return representation
        }
        let tiff = NSBitmapImageRep.representationOfImageReps(in: representations, using: .tiff,
                                                              properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
        try tiff.write(to: URL(fileURLWithPath: "packaging/dmg-background.tiff"))
    }
}
