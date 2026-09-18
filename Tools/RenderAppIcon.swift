//
//  RenderAppIcon.swift
//  Renders the shipping Elapse icon into the asset catalog.
//
//  Run with:  make icon
//
//  The subject and its geometry live in Regulator.swift; the palette is
//  `elapseBackground`. This file is only the plumbing that turns them into the
//  ten PNGs and the Contents.json that Xcode's actool expects.
//
//  Every size is drawn from scratch rather than downscaled from one 1024 render.
//  That matters more here than it would for a flat mark: below 32 pt the
//  composition changes outright (see `paintRegulatorSmall`), and a downscale
//  would have given a mosaic of the large one instead.
//
//  Not yet vectorised. The icon is painted raster, which is what made it possible
//  to judge it at all; turning it into Icon Composer layers is a separate pass
//  and until it happens there is no icon.json and no light/dark/clear/tinted
//  variants. The old Design/IconLayers SVGs described the previous concentric-ring
//  concept and have been removed rather than left to mislead.
//

import AppKit
import CoreGraphics
import Foundation

struct Slot {
    let points: Int
    let scale: Int
    var pixels: Int { points * scale }
    var filename: String { "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png" }
}

let slots = [16, 32, 128, 256, 512].flatMap { [Slot(points: $0, scale: 1), Slot(points: $0, scale: 2)] }

@main
enum RenderAppIcon {
    static func main() throws {
        let assets = URL(fileURLWithPath: "Sources/Elapse/Resources/Assets.xcassets",
                         isDirectory: true)
        let appIcon = assets.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
        try FileManager.default.createDirectory(at: appIcon, withIntermediateDirectories: true)

        let icon = Concept(slug: "elapse", title: "Elapse", blurb: "") { ctx, s in
            paintRegulator(ctx, s, elapseRegulator)
        }

        var entries: [String] = []
        for slot in slots {
            let image = renderIcon(icon, size: CGFloat(slot.pixels), background: elapseBackground)
            writePNG(image, to: appIcon.appendingPathComponent(slot.filename))
            entries.append("""
            {"filename":"\(slot.filename)","idiom":"mac","scale":"\(slot.scale)x","size":"\(slot.points)x\(slot.points)"}
            """.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        try #"{"info":{"author":"xcode","version":1}}"#
            .write(to: assets.appendingPathComponent("Contents.json"),
                   atomically: true, encoding: .utf8)
        try """
        {
          "images" : [
            \(entries.joined(separator: ",\n    "))
          ],
          "info" : { "author" : "xcode", "version" : 1 }
        }
        """.write(to: appIcon.appendingPathComponent("Contents.json"),
                  atomically: true, encoding: .utf8)

        // A preview sheet, for looking at what was just written without hunting
        // through the catalog. Gitignored, like the rest of Tools/out.
        let out = prepareOutputDirectory()
        writePNG(renderIcon(icon, size: 1024, background: elapseBackground),
                 to: out.appendingPathComponent("app-icon.png"))
        renderThumbnailStrip([icon], title: "Shipping icon at 16 / 32 / 64 / 128 / 256 pt",
                             sizes: [16, 32, 64, 128, 256], backgrounds: [elapseBackground],
                             to: out.appendingPathComponent("app-icon-sizes.png"))

        print("""
        Icon rendered — \(slots.count) PNGs → Sources/Elapse/Resources/Assets.xcassets/AppIcon.appiconset/
          palette: \(elapseBackground.name)
          preview: Tools/out/app-icon.png, Tools/out/app-icon-sizes.png
        """)
    }
}
