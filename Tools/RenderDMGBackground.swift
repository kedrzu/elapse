//
//  RenderDMGBackground.swift
//  Draws the picture behind the icons in Elapse.dmg's window.
//
//  Run with:  make dmg-background   → packaging/dmg-background.tiff (1x and 2x)
//
//  Dusk, as in the README's shots, with an arrow from Elapse to Applications.
//  Finder writes the icons' names over it, in black or in white: which one is
//  not documented, and reports differ. Both reach 4.5:1 only on a luminance
//  between 0.175 and 0.183, so the names sit on a flat band of that luminance,
//  and the tool refuses to write a picture where they would not be readable.
//
//  The window and the icon positions are packaging/dmg.py's.
//

import AppKit
import Foundation

private let window = CGSize(width: 600, height: 400)
private let iconY: CGFloat = 190
private let iconXs: [CGFloat] = [160, 440]
/// Where Finder writes the names under 128 pt icons, from the top.
private let labels: ClosedRange<CGFloat> = 252...292

private struct Stop {
    let y: CGFloat
    let hex: UInt32
}

/// From the top. The two equal stops are the band under the names.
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

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let title = NSAttributedString(
        string: "Drag Elapse to Applications",
        attributes: [.font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.white])
    title.draw(at: CGPoint(x: (window.width - title.size().width) / 2, y: window.height - 72))
    NSGraphicsContext.restoreGraphicsState()

    return context.makeImage()!
}

/// The lowest contrast black or white text gets on any pixel where Finder writes a name.
private func labelContrast(_ image: CGImage, scale: CGFloat) -> Double {
    let bitmap = NSBitmapImageRep(cgImage: image)
    func linear(_ value: CGFloat) -> Double {
        let v = Double(value)
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    var lowest = Double.infinity
    for centre in iconXs {
        for x in Int((centre - 80) * scale)..<Int((centre + 80) * scale) {
            for y in Int(labels.lowerBound * scale)..<Int(labels.upperBound * scale) {
                let colour = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                let luminance = 0.2126 * linear(colour.redComponent) + 0.7152 * linear(colour.greenComponent)
                    + 0.0722 * linear(colour.blueComponent)
                lowest = min(lowest, (luminance + 0.05) / 0.05, 1.05 / (luminance + 0.05))
            }
        }
    }
    return lowest
}

@main
enum RenderDMGBackground {
    static func main() throws {
        let representations = [CGFloat(1), 2].map { scale -> NSBitmapImageRep in
            let image = render(scale: scale)
            let contrast = labelContrast(image, scale: scale)
            guard contrast >= 4.5 else {
                FileHandle.standardError.write(Data("names under the icons get only \(contrast):1\n".utf8))
                exit(1)
            }
            print(String(format: "%.0fx: names at least %.2f:1", scale, contrast))
            let representation = NSBitmapImageRep(cgImage: image)
            // In points, so that Finder takes the second picture for the Retina one.
            representation.size = window
            return representation
        }
        let tiff = NSBitmapImageRep.representationOfImageReps(in: representations, using: .tiff,
                                                              properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
        try tiff.write(to: URL(fileURLWithPath: "packaging/dmg-background.tiff"))
    }
}
