//
//  RenderHUDPreview.swift
//  Renders the real pill, in every state it has, so it can be looked at.
//
//  Run with:  make hud-preview
//  Output:    Tools/out/hud.png  (gitignored)
//
//  This compiles the app's own `HUDModel` and `HUDContentView` and asks them for
//  the same columns the running app would draw. A hand-built copy would prove
//  nothing — the bug worth catching here is exactly the kind that comes from the
//  two drifting apart.
//
//  Drawn over a light backdrop and a dark one, because the pill floats over a
//  white editor at 10:00 and a black terminal at 10:01, and a colour ramp that
//  reads on one can disappear into the other. A third band shows the mirrored
//  arrangement the pill wears in a right-hand corner. The glass is approximated
//  with a flat translucent fill: close enough to judge contrast and colour, and
//  it keeps the tool free of the window server.
//

import AppKit
import Foundation

/// The size the design sheet was drawn at, and the app's default.
let previewScale: CGFloat = 20

@MainActor
func pill(_ model: HUDContentView.Model) -> NSImage {
    let view = HUDContentView(frame: .zero)
    view.update(model)
    let size = view.fittingSize
    view.frame = NSRect(origin: .zero, size: size)

    let card = NSSize(width: size.width + 24, height: size.height + 24)
    let out = NSImage(size: card)
    out.lockFocus()

    let body = NSRect(x: 12, y: 12, width: size.width, height: size.height)
    let radius = HUDContentView.cornerRadius(scale: model.scale, size: size)

    // The glass, standing in for `NSGlassEffectView(style: .regular)`. The pill
    // strokes its own edge, so there is no outline to draw here.
    NSColor(srgbRed: 0.110, green: 0.110, blue: 0.118, alpha: 0.95).setFill()
    NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius).fill()

    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: rep)
        // Through an NSImage with an explicit operation: `NSBitmapImageRep.draw`
        // copies rather than composites, so drawing the rep straight would erase
        // the glass underneath wherever the content is transparent — which is
        // most of it.
        let cached = NSImage(size: size)
        cached.addRepresentation(rep)
        cached.draw(in: body, from: .zero, operation: .sourceOver, fraction: 1)
    }

    out.unlockFocus()
    return out
}

@MainActor
func states(mirrored: Bool) -> [(String, HUDContentView.Model)] {
    let formatter = TimeFormatter()
    let builder = HUDModel(scale: previewScale, showsTodayTotal: true, mirrored: mirrored)

    func snapshot(session: TimeInterval = 0,
                  today: TimeInterval = 14820,
                  breakSeconds: TimeInterval = 0,
                  before: TimeInterval = 0) -> EngineSnapshot {
        var s = EngineSnapshot()
        s.continuousWorkSeconds = session
        s.todayActiveSeconds = today
        s.breakSeconds = breakSeconds
        s.sessionBeforeBreak = before
        return s
    }

    let cases: [(String, EngineSnapshot, HUDPresentation)] = [
        ("próg osiągnięty — 45:00", snapshot(session: 2700), .session(.normal)),
        ("podniesiony — 1:04:37", snapshot(session: 3877), .session(.elevated)),
        ("natarczywy — 1:22:00", snapshot(session: 4920), .session(.insistent)),
        ("pauza — 2:30", snapshot(breakSeconds: 150, before: 3133), .onBreak(.paused)),
        ("przerwa — 12:34", snapshot(breakSeconds: 754, before: 3133), .onBreak(.away)),
        ("przerwa ponad godzinę", snapshot(breakSeconds: 4500, before: 4059), .onBreak(.away)),
        ("bez sumy dziennej", snapshot(session: 2700, today: 0), .session(.normal)),
    ]

    return cases.compactMap { name, snap, presentation in
        builder.build(snap, presentation: presentation, formatter: formatter)
            .map { (name, $0) }
    }
}

@MainActor
func render() throws {
    struct Band {
        let backdrop: NSColor
        let ink: NSColor
        let caption: String
        let mirrored: Bool
    }

    let bands = [
        Band(backdrop: NSColor(white: 0.97, alpha: 1), ink: NSColor(white: 0.25, alpha: 1),
             caption: "NA JASNYM EDYTORZE", mirrored: false),
        Band(backdrop: NSColor(white: 0.08, alpha: 1), ink: NSColor(white: 0.75, alpha: 1),
             caption: "NA CZARNYM TERMINALU", mirrored: false),
        Band(backdrop: NSColor(white: 0.08, alpha: 1), ink: NSColor(white: 0.75, alpha: 1),
             caption: "LUSTRZANY — PRAWY RÓG EKRANU", mirrored: true),
    ]

    let rendered = bands.map { band in states(mirrored: band.mirrored).map { ($0.0, pill($0.1)) } }
    let all = rendered.flatMap { $0 }

    let label = NSFont.systemFont(ofSize: 11, weight: .medium)
    let gutter: CGFloat = 20
    let labelHeight: CGFloat = 20
    let columns = rendered.map(\.count).max() ?? 0
    let columnWidth = (all.map { $0.1.size.width }.max() ?? 0) + gutter
    let rowHeight = (all.map { $0.1.size.height }.max() ?? 0) + labelHeight + gutter

    let width = columnWidth * CGFloat(columns) + gutter
    let height = rowHeight * CGFloat(bands.count) + gutter

    let sheet = NSImage(size: NSSize(width: width, height: height))
    sheet.lockFocus()

    for (index, band) in bands.enumerated() {
        let top = height - CGFloat(index) * rowHeight
        let strip = NSRect(x: 0, y: top - rowHeight, width: width, height: rowHeight)
        band.backdrop.setFill()
        strip.fill()

        for (column, entry) in rendered[index].enumerated() {
            let slot = gutter / 2 + CGFloat(column) * columnWidth
            entry.1.draw(at: NSPoint(x: slot + (columnWidth - entry.1.size.width) / 2,
                                     y: strip.minY + labelHeight + gutter / 4),
                         from: .zero, operation: .sourceOver, fraction: 1)

            let text = NSAttributedString(string: entry.0, attributes: [
                .font: label, .foregroundColor: band.ink,
            ])
            text.draw(at: NSPoint(x: slot + (columnWidth - text.size().width) / 2,
                                  y: strip.minY + gutter / 4))
        }

        let caption = NSAttributedString(string: band.caption, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: band.ink,
        ])
        caption.draw(at: NSPoint(x: gutter / 2, y: top - labelHeight))
    }

    sheet.unlockFocus()

    guard let tiff = sheet.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("could not encode the preview")
    }
    let dir = URL(fileURLWithPath: "Tools/out", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try png.write(to: dir.appendingPathComponent("hud.png"))
    print("HUD states → Tools/out/hud.png")
}

@main
enum RenderHUDPreview {
    static func main() throws {
        try MainActor.assumeIsolated {
            // No bundle here, so the app's own registration never runs. Same
            // code path, repo paths instead of resource URLs.
            let resources = URL(fileURLWithPath: "Sources/Elapse/Resources", isDirectory: true)
            HUDFonts.register((try? FileManager.default.contentsOfDirectory(
                at: resources.appendingPathComponent("Fonts"),
                includingPropertiesForKeys: nil)) ?? [])
            HUDIcons.searchPaths = [resources.appendingPathComponent("Icons")]
            try render()
        }
    }
}
