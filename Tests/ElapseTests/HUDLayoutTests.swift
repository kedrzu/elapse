import AppKit
import Testing
@testable import Elapse

/// The one failure mode of a hand-drawn view is a size that disagrees with what
/// gets drawn into it. `HUDContentView.layout` is the shared arithmetic that
/// makes those two agree, so it is what these tests hold still — no AppKit view
/// harness, no snapshots, just the numbers both callers read.
///
/// Most of these assert one of the two promises the horizontal pill makes: its
/// height never changes, and neither does the position of the number it exists
/// to show. Everything else in the composition is allowed to move.
@Suite("HUD layout")
@MainActor
struct HUDLayoutTests {

    private let scale: CGFloat = 20

    // MARK: Building real states

    /// The seven states the pill actually has, built through the real
    /// `HUDModel` rather than hand-assembled — a layout invariant that only
    /// holds for columns a test invented is not an invariant.
    private func built(_ presentation: HUDPresentation,
                       session: TimeInterval = 0,
                       today: TimeInterval = 14820,
                       breakSeconds: TimeInterval = 0,
                       before: TimeInterval = 0,
                       mirrored: Bool = false) -> HUDContentView.Model {
        var snapshot = EngineSnapshot()
        snapshot.continuousWorkSeconds = session
        snapshot.todayActiveSeconds = today
        snapshot.breakSeconds = breakSeconds
        snapshot.sessionBeforeBreak = before

        let builder = HUDModel(scale: scale, showsTodayTotal: true, mirrored: mirrored)
        return builder.build(snapshot, presentation: presentation, formatter: TimeFormatter())!
    }

    private func everyState(mirrored: Bool = false) -> [HUDContentView.Model] {
        [built(.session(.normal), session: 2700, mirrored: mirrored),
         built(.session(.elevated), session: 3877, mirrored: mirrored),
         built(.session(.insistent), session: 4920, mirrored: mirrored),
         built(.onBreak(.paused), breakSeconds: 150, before: 3133, mirrored: mirrored),
         built(.onBreak(.away), breakSeconds: 754, before: 3133, mirrored: mirrored),
         built(.onBreak(.away), breakSeconds: 4500, before: 4059, mirrored: mirrored),
         built(.session(.normal), session: 2700, today: 0, mirrored: mirrored)]
    }

    private func column(_ label: String, _ value: String,
                        primary: Bool = false) -> HUDContentView.Column {
        HUDContentView.Column(label: label, value: value,
                              isPrimary: primary, accessibility: "\(label) \(value)")
    }

    private func model(_ columns: [HUDContentView.Column],
                       symbol: String? = "hourglass",
                       mirrored: Bool = false) -> HUDContentView.Model {
        HUDContentView.Model(symbol: symbol, columns: columns,
                             accent: .calm, scale: scale, mirrored: mirrored)
    }

    // MARK: The two promises

    /// A HUD whose height moves makes the eye re-find the number on every
    /// transition, which is the loudest thing a passive readout can do. The
    /// height comes from the tile, so nothing in the content can touch it.
    @Test("Every state is exactly as tall as every other")
    func heightIsConstant() throws {
        let heights = (everyState() + everyState(mirrored: true))
            .map { HUDContentView.layout($0).size.height }
        let first = try #require(heights.first)
        #expect(heights.allSatisfy { $0 == first })
        // Padding plus the tile, and nothing else: 12 + 40 + 13 at scale 20.
        #expect(first == 65)
    }

    /// The primary number is the one fixed point of the whole design. Its
    /// distance from the leading edge is padding, tile and one gap — none of
    /// which know how many context columns happen to be present.
    @Test("The primary number never moves, whatever else appears beside it")
    func primaryValueIsAnchored() throws {
        let origins = everyState().map { HUDContentView.layout($0).columns[0].valueOrigin.x }
        let first = try #require(origins.first)
        #expect(origins.allSatisfy { $0 == first })
        #expect(first == 68)   // 14 leading pad + 40 tile + 14 gap
    }

    /// Mirroring extends that promise to a pill in a right-hand corner, where
    /// the window is pinned by its trailing edge. The tile moves to that edge
    /// and the columns read inward from it, so the number's distance from the
    /// pinned edge is the constant instead.
    @Test("Mirrored, the primary number is anchored to the trailing edge")
    func mirroredAnchorsToTheTrailingEdge() throws {
        let layouts = everyState(mirrored: true).map { HUDContentView.layout($0) }
        let insets = layouts.map { $0.size.width - ($0.columns[0].x + $0.columns[0].width) }
        let first = try #require(insets.first)
        #expect(insets.allSatisfy { $0 == first })
        #expect(first == 68)

        // And the tile really is against that edge, not the other one.
        for layout in layouts {
            #expect(layout.size.width - layout.tile.maxX == 14)
        }
    }

    /// Mirroring rearranges the pill without resizing it, so the window must
    /// not move when a drag carries the HUD across the screen's centre line.
    @Test("Mirroring costs no width")
    func mirroringDoesNotResize() {
        for (plain, flipped) in zip(everyState(), everyState(mirrored: true)) {
            #expect(HUDContentView.layout(plain).size == HUDContentView.layout(flipped).size)
            #expect(!plain.metricsDiffer(from: flipped))
        }
    }

    // MARK: Composition

    /// The vertical padding is deliberately uneven — 12 over the tile, 13
    /// under — so the band reads as optically centred rather than measured.
    /// That makes the panel's own midpoint the wrong thing to check against.
    @Test("The tile is square, scaled, and sits on the design's padding")
    func tileIsSquare() {
        let layout = HUDContentView.layout(model([column("PRACA", "45:00", primary: true)]))
        #expect(layout.tile.width == scale * 2)
        #expect(layout.tile.height == scale * 2)
        #expect(layout.tile.minY == 13)
        #expect(layout.size.height - layout.tile.maxY == 12)
        #expect(layout.icon.width == scale * 1.25)
        #expect(layout.tile.contains(layout.icon))
    }

    @Test("A rule sits between each pair of columns and nowhere else")
    func rulesSitBetweenColumns() {
        let layout = HUDContentView.layout(model([
            column("PRZERWA", "12:34", primary: true),
            column("PRACA", "52:13"),
            column("DZIŚ", "4h 07m"),
        ]))

        #expect(layout.rules.count == 2)
        for (index, rule) in layout.rules.enumerated() {
            let left = layout.columns[index]
            let right = layout.columns[index + 1]
            #expect(rule.minX >= left.x + left.width)
            #expect(rule.maxX <= right.x)
            #expect(rule.midY == layout.tile.midY)
            #expect(rule.height < layout.tile.height)
            #expect(rule.maxY < layout.size.height)
        }
    }

    @Test("A single column brings no rule with it")
    func oneColumnHasNoRule() {
        let layout = HUDContentView.layout(model([column("PRACA", "45:00", primary: true)]))
        #expect(layout.rules.isEmpty)
        #expect(layout.columns.count == 1)
        #expect(layout.columns[0].x > layout.tile.maxX)
    }

    @Test("Dropping the tile drops its width too")
    func tilelessIsNarrower() {
        let columns = [column("PRACA", "45:00", primary: true)]
        let withTile = HUDContentView.layout(model(columns))
        let without = HUDContentView.layout(model(columns, symbol: nil))
        #expect(without.size.width < withTile.size.width)
        #expect(without.tile == .zero)
    }

    /// With a monospaced face the slot cannot change width as the digits roll
    /// over, so a ticking clock never resizes the window.
    @Test("Values of the same shape occupy the same slot")
    func slotAbsorbsDigits() {
        let a = HUDContentView.layout(model([column("PRACA", "11:11", primary: true)]))
        let b = HUDContentView.layout(model([column("PRACA", "48:00", primary: true)]))
        let longer = HUDContentView.layout(model([column("PRACA", "1:02:13", primary: true)]))

        #expect(a.size == b.size)
        #expect(longer.size.width > a.size.width)
    }

    @Test("One setting scales the whole composition")
    func scaleDrivesEverything() {
        let columns = [column("PRACA", "45:00", primary: true), column("DZIŚ", "4h 07m")]
        let small = HUDContentView.layout(
            HUDContentView.Model(symbol: "hourglass", columns: columns, scale: 12))
        let large = HUDContentView.layout(
            HUDContentView.Model(symbol: "hourglass", columns: columns, scale: 28))

        #expect(small.size.width < large.size.width)
        #expect(small.size.height < large.size.height)
        #expect(small.cornerRadius < large.cornerRadius)
        #expect(small.tile.width < large.tile.width)
    }

    // MARK: Resize gate

    /// A resize animates a window; a redraw does not. Everything that changes
    /// once a second has to fall on the cheap side of this line.
    @Test("Only a change of shape resizes the window")
    func metricsDiffer() {
        let base = model([column("PRACA", "52:13", primary: true), column("DZIŚ", "4h 07m")])

        var recoloured = base
        recoloured.accent = .insistent
        #expect(recoloured != base)
        #expect(!recoloured.metricsDiffer(from: base))

        var reglyphed = base
        reglyphed.symbol = "footprints"
        #expect(!reglyphed.metricsDiffer(from: base))

        var ticked = base
        ticked.columns[0].value = "48:00"
        #expect(!ticked.metricsDiffer(from: base))

        var pastAnHour = base
        pastAnHour.columns[0].value = "1:02:13"
        #expect(pastAnHour.metricsDiffer(from: base))

        var relabelled = base
        relabelled.columns[0].label = "PRZERWA"
        #expect(relabelled.metricsDiffer(from: base))

        var extra = base
        extra.columns.append(column("PRACA", "52:13"))
        #expect(extra.metricsDiffer(from: base))

        var tileless = base
        tileless.symbol = nil
        #expect(tileless.metricsDiffer(from: base))

        var bigger = base
        bigger.scale = 28
        #expect(bigger.metricsDiffer(from: base))
    }

    // MARK: Contents

    /// The grammar the redesign exists to impose: one primary column, always
    /// first, and every column labelled.
    @Test("Every state has exactly one labelled primary column, and it leads")
    func exactlyOnePrimaryColumn() {
        for model in everyState() {
            #expect(model.columns.filter(\.isPrimary).count == 1)
            #expect(model.columns.first?.isPrimary == true)
            #expect(model.columns.allSatisfy { !$0.label.isEmpty && !$0.value.isEmpty })
            #expect(model.symbol != nil)
        }
    }

    @Test("A break keeps the session it interrupted, and the daily total can be turned off")
    func columnSets() {
        #expect(built(.session(.normal), session: 2700).columns.map(\.label)
            == [HUDStrings.work, HUDStrings.today])
        #expect(built(.onBreak(.away), breakSeconds: 754, before: 3133).columns.map(\.label)
            == [HUDStrings.restBreak, HUDStrings.work, HUDStrings.today])
        #expect(built(.onBreak(.paused), breakSeconds: 150, before: 3133).columns.first?.label
            == HUDStrings.paused)
        #expect(built(.session(.normal), session: 2700, today: 0).columns.map(\.label)
            == [HUDStrings.work])
    }
}
