//
//  RenderMenuBarGlyph.swift
//  Renders the real menu-bar glyph so it can be looked at.
//
//  Run with:  make menubar-preview
//  Output:    Tools/out/menubar.png  (gitignored)
//
//  This compiles the app's own MenuBarController and calls its `glyph()`. A
//  redrawn copy would prove nothing: the bug worth catching here is exactly the
//  kind that comes from the two drifting apart.
//
//  Shown at 1x and at 4x, on a light bar and a dark one, because a template image
//  is only an alpha mask — the system tints it either way and a shape that works
//  in one can silt up in the other.
//

import AppKit
import Foundation

func tinted(_ image: NSImage, _ color: NSColor, scale: CGFloat) -> NSImage {
    let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
    let out = NSImage(size: size)
    out.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .none
    image.draw(in: NSRect(origin: .zero, size: size))
    color.set()
    NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
    out.unlockFocus()
    return out
}

@MainActor
func render() throws {
    let glyph = MenuBarController.glyph()
    let bars: [(NSColor, NSColor, String)] = [
        (NSColor(white: 0.96, alpha: 1), .black, "light menu bar"),
        (NSColor(white: 0.13, alpha: 1), .white, "dark menu bar"),
    ]
    let scales: [CGFloat] = [1, 2, 4, 8]
    let pad: CGFloat = 28
    let gap: CGFloat = 26
    let rowH: CGFloat = 18 * 8 + 44
    let width = pad * 2 + scales.reduce(0) { $0 + 18 * $1 + gap }
    let height = pad * 2 + rowH * CGFloat(bars.count)

    let out = NSImage(size: NSSize(width: width, height: height))
    out.lockFocus()
    NSColor(white: 0.06, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    for (i, bar) in bars.enumerated() {
        let y = height - pad - rowH * CGFloat(i + 1)
        bar.0.setFill()
        NSRect(x: pad, y: y + 30, width: width - pad * 2, height: rowH - 40).fill()
        var x = pad + gap / 2
        for scale in scales {
            let side = 18 * scale
            let image = tinted(glyph, bar.1, scale: scale)
            image.draw(in: NSRect(x: x, y: y + 30 + (rowH - 40 - side) / 2,
                                  width: side, height: side))
            let label = NSAttributedString(
                string: "\(Int(scale))x",
                attributes: [.font: NSFont.systemFont(ofSize: 12),
                             .foregroundColor: NSColor(white: 1, alpha: 0.5)])
            label.draw(at: NSPoint(x: x, y: y + 8))
            x += side + gap
        }
    }
    out.unlockFocus()

    guard let tiff = out.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("could not encode the preview")
    }
    let dir = URL(fileURLWithPath: "Tools/out", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try png.write(to: dir.appendingPathComponent("menubar.png"))
    print("Menu-bar glyph → Tools/out/menubar.png")
}

@main
enum RenderMenuBarGlyph {
    static func main() throws {
        try MainActor.assumeIsolated { try render() }
    }
}
