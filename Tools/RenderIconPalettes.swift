//
//  RenderIconPalettes.swift
//  Puts the chosen clock on every candidate background at once.
//
//  Run with:  make icon-palettes
//  Output:    Tools/out/  (gitignored)
//
//  Shape was settled first, deliberately: a palette can make a bad composition
//  look expensive for about a second. Now that the composition is fixed, the only
//  question left is what the clock hangs against.
//
//  The constraint the clock imposes: it is brass and cream, which are warm and
//  light. A warm background gives it nothing to separate from — the bezel and the
//  backdrop melt together, worst of all at small sizes. So the interesting
//  candidates are cool or dark, and the warm ones are here mainly to prove it.
//

import AppKit
import CoreGraphics
import Foundation

let diagonal = (start: CGPoint(x: 0.0, y: 1.0), end: CGPoint(x: 1.0, y: 0.0))

let palettes: [Background] = [
    Background(name: "Dusk",      stops: [rgb(0x7E63E8), rgb(0x2A1B57)]),
    Background(name: "Indigo",    stops: [rgb(0x4A62E0), rgb(0x121A44)]),
    Background(name: "Aubergine", stops: [rgb(0x7B3FA8), rgb(0x24103F)]),
    Background(name: "Wine",      stops: [rgb(0xC24273), rgb(0x3C0F2C)]),
    Background(name: "Ember",     stops: [rgb(0xF4863C), rgb(0x7A1F2E)]),
    Background(name: "Teal",      stops: [rgb(0x18A5AE), rgb(0x08394C)]),
    Background(name: "Emerald",   stops: [rgb(0x2FA765), rgb(0x0C3A2A)]),
    Background(name: "Ocean",     stops: [rgb(0x2E7BDC), rgb(0x0C1F3F)]),
    Background(name: "Slate",     stops: [rgb(0x737F9B), rgb(0x20242F)]),
    Background(name: "Ink",       stops: [rgb(0x3C4257), rgb(0x14161F)]),
    Background(name: "Sunrise",   stops: [rgb(0xF3B93E), rgb(0xE2506B), rgb(0x7B2C93)],
               start: diagonal.start, end: diagonal.end),
    Background(name: "Nightfall", stops: [rgb(0x5AC8E8), rgb(0x4A5BD6), rgb(0x1B1147)],
               start: diagonal.start, end: diagonal.end),
]

let concepts: [Concept] = palettes.map { palette in
    Concept(slug: "palette-" + palette.name.lowercased(), title: palette.name, blurb: "") { ctx, s in
        paintRegulator(ctx, s, elapseRegulator)
    }
}

@main
enum RenderIconPalettes {
    static func main() {
        let out = prepareOutputDirectory()
        for (concept, palette) in zip(concepts, palettes) {
            writePNG(renderIcon(concept, size: 1024, background: palette),
                     to: out.appendingPathComponent("\(concept.slug).png"))
        }
        renderContactSheet(concepts, title: "Elapse — the same clock, twelve backgrounds",
                           columns: 4, backgrounds: palettes,
                           to: out.appendingPathComponent("palettes-sheet.png"))
        renderThumbnailStrip(concepts,
                             title: "Palettes at 16 / 32 / 64 / 128 pt — where a low-contrast backdrop shows",
                             backgrounds: palettes,
                             to: out.appendingPathComponent("palettes-small.png"))
        print("""
        Painted \(palettes.count) palettes into Tools/out/
          palettes-sheet.png — the grid
          palettes-small.png — the same twelve at 16/32/64/128 pt
        """)
    }
}
