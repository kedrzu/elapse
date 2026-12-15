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
//  reads on one can disappear into the other. The glass is approximated with a
//  flat translucent fill: close enough to judge contrast and colour, and it
//  keeps the tool free of the window server.
//

import AppKit
import Foundation

/// The size the design sheet was drawn at, and the app's default.
let previewScale: CGFloat = 20

@MainActor
func pill(_ state: HUDRenderState) -> NSImage {
    let view = HUDContentView(frame: .zero)
    view.adopt(state)
    let size = state.size
    view.frame = NSRect(origin: .zero, size: size)

    let card = NSSize(width: size.width + 24, height: size.height + 24)
    let out = NSImage(size: card)
    out.lockFocus()

    let body = NSRect(x: 12, y: 12, width: size.width, height: size.height)
    let radius = state.cornerRadius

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

/// The pill with the day's-output capsule to its right, the way the panel
/// lays them out: the gap and the capsule's own glass come from the app's
/// `OutputCapsule`, the drawing from the app's `OutputCapsuleView`.
@MainActor
func pillWithCapsule(_ state: HUDRenderState, _ model: OutputCapsuleModel) -> NSImage {
    let pillImage = pill(state)
    let layout = OutputCapsule.layout(model)
    let view = OutputCapsuleView(frame: NSRect(origin: .zero, size: layout.size))
    view.retarget(model)

    let gap = OutputCapsule.Metrics(scale: model.scale).gap
    let card = NSSize(width: pillImage.size.width + gap + layout.size.width,
                      height: max(pillImage.size.height, layout.size.height + 24))
    let out = NSImage(size: card)
    out.lockFocus()
    pillImage.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)

    // `pill` pads its card by 12 on every side.
    let body = NSRect(x: pillImage.size.width - 12 + gap, y: 12,
                      width: layout.size.width, height: layout.size.height)
    NSColor(srgbRed: 0.110, green: 0.110, blue: 0.118, alpha: 0.95).setFill()
    NSBezierPath(roundedRect: body, xRadius: layout.cornerRadius, yRadius: layout.cornerRadius).fill()
    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: rep)
        let cached = NSImage(size: layout.size)
        cached.addRepresentation(rep)
        cached.draw(in: body, from: .zero, operation: .sourceOver, fraction: 1)
    }
    out.unlockFocus()
    return out
}

/// The capsule's states from `design.pen` (frame `jfdpL`, variant A), each
/// beside the same session pill.
@MainActor
func capsuleStates(scale: CGFloat = previewScale,
                   only names: Set<String>? = nil) -> [(String, NSImage)] {
    var snapshot = EngineSnapshot()
    snapshot.continuousWorkSeconds = 3877
    snapshot.todayActiveSeconds = 14820
    guard let model = HUDModel(scale: scale).build(snapshot, presentation: .session,
                                                   formatter: TimeFormatter())
    else { return [] }
    let state = HUDContentView.renderState(for: model)

    func output(_ landed: Int, _ stacks: Int, prs: Int, added: Int = 1300, deleted: Int = 312,
                lines: Bool = false, stale: TimeInterval? = nil) -> OutputCapsuleModel {
        OutputCapsuleModel(landed: landed, landedNorm: 7, stacks: stacks, stacksNorm: 7,
                           openedPRs: prs, added: added, deleted: deleted,
                           showLines: lines, stale: stale.map(OutputStaleness.age), scale: scale)
    }

    let cases: [(String, OutputCapsuleModel)] = [
        ("rano — 0 / 0", output(0, 0, prs: 0)),
        ("zwykły — 4 / 6 w 11", output(4, 6, prs: 11)),
        ("ponad normę — 9 / 9 w 18", output(9, 9, prs: 18)),
        ("wielki dzień — 35 / 27 w 29", output(35, 27, prs: 29)),
        ("z liniami — +1,3k / −312", output(4, 6, prs: 11, lines: true)),
        ("dane sprzed 3 h", output(4, 6, prs: 11, lines: true, stale: 3 * 3600)),
        ("dane sprzed 2 d", output(4, 6, prs: 11, stale: 2 * 86_400)),
        ("nigdy nie pobrano", OutputCapsuleModel(landed: 0, landedNorm: 7, stacks: 0, stacksNorm: 7,
                                                 openedPRs: 0, added: 0, deleted: 0,
                                                 stale: .neverFetched, scale: scale)),
        ("bez normy — 3 / 2 w 4", OutputCapsuleModel(landed: 3, landedNorm: nil, stacks: 2,
                                                     stacksNorm: nil, openedPRs: 4, added: 0,
                                                     deleted: 0, scale: scale)),
    ]
    return cases
        .filter { names?.contains($0.0) ?? true }
        .map { ("\($0.0) @\(Int(scale))", pillWithCapsule(state, $0.1)) }
}

@MainActor
func states() -> [(String, HUDRenderState)] {
    let formatter = TimeFormatter()
    let builder = HUDModel(scale: previewScale)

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
        ("próg osiągnięty — 45:00", snapshot(session: 2700), .session),
        ("godzina — 1:04:37", snapshot(session: 3877), .session),
        ("ponad godzina — 1:22:00", snapshot(session: 4920), .session),
        ("pauza — 2:30", snapshot(breakSeconds: 150, before: 3133), .onBreak(.paused)),
        ("przerwa — 12:34", snapshot(breakSeconds: 754, before: 3133), .onBreak(.away)),
        ("przerwa ponad godzinę", snapshot(breakSeconds: 4500, before: 4059), .onBreak(.away)),
        ("powrót z pauzy — 12:03", snapshot(session: 723), .session),
        ("bez sumy dziennej", snapshot(session: 2700, today: 0), .session),
    ]

    return cases.compactMap { name, snap, presentation in
        builder.build(snap, presentation: presentation, formatter: formatter)
            .map { (name, HUDContentView.renderState(for: $0)) }
    }
}

/// The transition itself, frozen at five points along its own curve.
///
/// The one thing `make hud-preview` could not show before: whether the columns
/// really do slide apart to make room for the tile, or whether the pill just
/// blinks from one arrangement into another. Built out of the same pure
/// `interpolated` the running app calls sixty times a second, read through the
/// same easing — so if this strip looks right, the animation is right.
@MainActor
func transitionStrip() -> [(String, HUDRenderState)] {
    let formatter = TimeFormatter()
    let builder = HUDModel(scale: previewScale)

    var working = EngineSnapshot()
    working.continuousWorkSeconds = 3133
    working.todayActiveSeconds = 14820

    var paused = EngineSnapshot()
    paused.breakSeconds = 150
    paused.sessionBeforeBreak = 3133
    paused.todayActiveSeconds = 14820

    guard let a = builder.build(working, presentation: .session, formatter: formatter),
          let b = builder.build(paused, presentation: .onBreak(.paused), formatter: formatter)
    else { return [] }

    let from = HUDContentView.renderState(for: a)
    let to = HUDContentView.renderState(for: b)

    return [0, 0.25, 0.5, 0.75, 1].map { t in
        ("t = \(t)", HUDRenderState.interpolated(from: from, to: to,
                                                 t: HUDEasing.easeInOut(CGFloat(t))))
    }
}

@MainActor
func render() throws {
    struct Band {
        let backdrop: NSColor
        let ink: NSColor
        let caption: String
        let cells: [(String, NSImage)]
    }

    func pills(_ cells: [(String, HUDRenderState)]) -> [(String, NSImage)] {
        cells.map { ($0.0, pill($0.1)) }
    }

    let light = NSColor(white: 0.97, alpha: 1), lightInk = NSColor(white: 0.25, alpha: 1)
    let dark = NSColor(white: 0.08, alpha: 1), darkInk = NSColor(white: 0.75, alpha: 1)
    let capsules = capsuleStates()
    let bands = [
        Band(backdrop: light, ink: lightInk, caption: "NA JASNYM EDYTORZE", cells: pills(states())),
        Band(backdrop: dark, ink: darkInk, caption: "NA CZARNYM TERMINALU", cells: pills(states())),
        // Only over the dark backdrop: the transition is about movement, not
        // about contrast, and a second copy of it would double the sheet.
        Band(backdrop: dark, ink: darkInk, caption: "PRZEJŚCIE — PRACA → PAUZA",
             cells: pills(transitionStrip())),
        // The capsule is wide, so its states take three rows of their own.
        Band(backdrop: dark, ink: darkInk, caption: "DOROBEK DNIA — KAPSUŁA",
             cells: Array(capsules.prefix(3))),
        Band(backdrop: dark, ink: darkInk, caption: "DOROBEK DNIA — KAPSUŁA",
             cells: Array(capsules.dropFirst(3).prefix(2))),
        Band(backdrop: light, ink: lightInk, caption: "DOROBEK DNIA — KAPSUŁA",
             cells: Array(capsules.dropFirst(5))),
        Band(backdrop: dark, ink: darkInk, caption: "DOROBEK DNIA — SKALA",
             cells: capsuleStates(scale: 12, only: ["dane sprzed 3 h"])
                + capsuleStates(scale: 28, only: ["z liniami — +1,3k / −312"])),
    ]

    let label = NSFont.systemFont(ofSize: 11, weight: .medium)
    let gutter: CGFloat = 20
    let labelHeight: CGFloat = 20
    // Each band lays its cells out at its own column width.
    let columnWidths = bands.map { ($0.cells.map { $0.1.size.width }.max() ?? 0) + gutter }
    let rowHeights = bands.map { ($0.cells.map { $0.1.size.height }.max() ?? 0) + labelHeight + gutter }

    let width = zip(bands, columnWidths).map { CGFloat($0.cells.count) * $1 }.max().map { $0 + gutter } ?? gutter
    let height = rowHeights.reduce(0, +) + gutter

    let sheet = NSImage(size: NSSize(width: width, height: height))
    sheet.lockFocus()

    var top = height
    for (index, band) in bands.enumerated() {
        let rowHeight = rowHeights[index], columnWidth = columnWidths[index]
        defer { top -= rowHeight }
        let strip = NSRect(x: 0, y: top - rowHeight, width: width, height: rowHeight)
        band.backdrop.setFill()
        strip.fill()

        for (column, entry) in band.cells.enumerated() {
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
