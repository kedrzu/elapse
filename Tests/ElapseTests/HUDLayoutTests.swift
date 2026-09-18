import AppKit
import Testing
@testable import Elapse

/// The one failure mode of a hand-drawn view is a size that disagrees with what
/// gets drawn into it. `HUDContentView.layout` is the shared arithmetic that
/// makes those two agree, so it is what these tests hold still — no AppKit view
/// harness, no snapshots, just the numbers both callers read.
@Suite("HUD layout")
@MainActor
struct HUDLayoutTests {

    private func row(_ text: String,
                     symbol: String? = "hourglass",
                     caption: String? = nil,
                     size: CGFloat = 26,
                     chip: Bool = false) -> HUDContentView.Row {
        HUDContentView.Row(symbol: symbol, text: text, caption: caption,
                           fontSize: size, weight: .semibold, tone: .session(.normal),
                           chip: chip, accessibility: text)
    }

    @Test("A single row sits inside the size it asked for")
    func oneRowFits() {
        let model = HUDContentView.Model(rows: [row("52:13")], scale: 26)
        let layout = HUDContentView.layout(model)
        let frame = layout.frames[0]

        #expect(layout.frames.count == 1)
        #expect(layout.separator == nil)
        #expect(frame.glyph != nil)
        #expect(frame.glyph!.minX > 0)
        #expect(frame.textOrigin.x > frame.glyph!.maxX)
        #expect(frame.textOrigin.y > 0)
        #expect(frame.textOrigin.x < layout.size.width)
    }

    /// The whole reason the glyph gets a column of its own. `pause.circle.fill`
    /// and `figure.walk` have quite different advances, and without a fixed
    /// column the pill would change width when the break state changes.
    @Test("Swapping the glyph cannot move the text or resize the pill")
    func glyphColumnIsFixed() {
        let a = HUDContentView.layout(
            HUDContentView.Model(rows: [row("12:34", symbol: "hourglass")], scale: 26))
        let b = HUDContentView.layout(
            HUDContentView.Model(rows: [row("12:34", symbol: "figure.walk")], scale: 26))

        #expect(a.size == b.size)
        #expect(a.frames[0].textOrigin == b.frames[0].textOrigin)
    }

    /// Tabular figures plus the width template: every value of the same shape
    /// measures the same, so a ticking clock never makes the window breathe.
    @Test("Same-shaped values produce the same size")
    func sameShapeSameSize() {
        let narrow = HUDContentView.layout(HUDContentView.Model(rows: [row("11:11")], scale: 26))
        let wide = HUDContentView.layout(HUDContentView.Model(rows: [row("48:00")], scale: 26))
        #expect(narrow.size == wide.size)

        let longer = HUDContentView.layout(HUDContentView.Model(rows: [row("1:02:13")], scale: 26))
        #expect(longer.size.width > narrow.size.width)
    }

    @Test("A caption widens the row it is on")
    func captionsCost() {
        let bare = HUDContentView.layout(HUDContentView.Model(rows: [row("47m")], scale: 26))
        let worded = HUDContentView.layout(
            HUDContentView.Model(rows: [row("47m", caption: "today")], scale: 26))

        #expect(worded.size.width > bare.size.width)
        #expect(worded.frames[0].captionOrigin != nil)
        #expect(worded.frames[0].captionOrigin!.x > worded.frames[0].textOrigin.x)
    }

    @Test("Rows stack downwards and the separator lands between them")
    func rowsStack() {
        let model = HUDContentView.Model(
            rows: [row("52:13"), row("4h 07m", caption: "today", size: 16, chip: true)],
            separatorAfter: 0, scale: 26)
        let layout = HUDContentView.layout(model)

        #expect(layout.frames.count == 2)
        // Bottom-left origin, so a later row sits lower.
        #expect(layout.frames[1].textOrigin.y < layout.frames[0].textOrigin.y)
        #expect(layout.separator != nil)
        let rule = layout.separator!
        #expect(rule.maxY < layout.frames[0].textOrigin.y)
        #expect(rule.minY > layout.frames[1].textOrigin.y)
        #expect(rule.minX > 0)
        #expect(rule.maxX < layout.size.width)
    }

    @Test("A chip wraps its own row and nothing else")
    func chipsWrapTheirRow() {
        let model = HUDContentView.Model(
            rows: [row("52:13"), row("4h 07m", caption: "today", size: 16, chip: true)],
            separatorAfter: 0, scale: 26)
        let layout = HUDContentView.layout(model)

        #expect(layout.frames[0].chip == nil)
        let chip = try! #require(layout.frames[1].chip)
        #expect(chip.minX < layout.frames[1].textOrigin.x)
        #expect(chip.maxX > layout.frames[1].textOrigin.x)
        #expect(chip.height > 0)
        #expect(chip.minX > 0 && chip.maxX < layout.size.width)
    }

    @Test("Everything scales from the one setting")
    func scaleDrivesEverything() {
        let small = HUDContentView.layout(HUDContentView.Model(rows: [row("52:13", size: 14)], scale: 14))
        let large = HUDContentView.layout(HUDContentView.Model(rows: [row("52:13", size: 34)], scale: 34))

        #expect(large.size.width > small.size.width)
        #expect(large.size.height > small.size.height)
    }

    /// A model is only worth resizing the window for when its *shape* changed.
    /// A tier step recolours; a digit rolling over does not even do that.
    @Test("Only a change of shape counts as a resize")
    func metricsDiffer() {
        let base = HUDContentView.Model(rows: [row("52:13")], scale: 26)

        var recoloured = base
        recoloured.rows[0].tone = .onBreak(.away)
        recoloured.tint = .red
        #expect(!recoloured.metricsDiffer(from: base))
        #expect(recoloured != base)

        var reglyphed = base
        reglyphed.rows[0].symbol = "figure.walk"
        #expect(!reglyphed.metricsDiffer(from: base))

        var sameShape = base
        sameShape.rows[0].text = "48:00"
        #expect(!sameShape.metricsDiffer(from: base))

        var longer = base
        longer.rows[0].text = "1:02:13"
        #expect(longer.metricsDiffer(from: base))

        var dropped = base
        dropped.rows[0].symbol = nil
        #expect(dropped.metricsDiffer(from: base))
    }
}
