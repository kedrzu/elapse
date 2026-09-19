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
                       before: TimeInterval = 0) -> HUDContentView.Model {
        var snapshot = EngineSnapshot()
        snapshot.continuousWorkSeconds = session
        snapshot.todayActiveSeconds = today
        snapshot.breakSeconds = breakSeconds
        snapshot.sessionBeforeBreak = before

        let builder = HUDModel(scale: scale, showsTodayTotal: true)
        return builder.build(snapshot, presentation: presentation, formatter: TimeFormatter())!
    }

    private func everyState() -> [HUDContentView.Model] {
        [built(.session, session: 2700),
         built(.session, session: 3877),
         built(.session, session: 4920),
         built(.onBreak(.paused), breakSeconds: 150, before: 3133),
         built(.onBreak(.away), breakSeconds: 754, before: 3133),
         built(.onBreak(.away), breakSeconds: 4500, before: 4059),
         built(.session, session: 2700, today: 0)]
    }

    private func column(_ label: String, _ value: String,
                        primary: Bool = false) -> HUDContentView.Column {
        HUDContentView.Column(label: label, value: value,
                              isPrimary: primary, accessibility: "\(label) \(value)")
    }

    private func model(_ columns: [HUDContentView.Column],
                       symbol: String? = "hourglass") -> HUDContentView.Model {
        HUDContentView.Model(symbol: symbol, columns: columns,
                             accent: .session, scale: scale)
    }

    // MARK: The two promises

    /// A HUD whose height moves makes the eye re-find the number on every
    /// transition, which is the loudest thing a passive readout can do. The
    /// height comes from the tile, so nothing in the content can touch it.
    @Test("Every state is exactly as tall as every other")
    func heightIsConstant() throws {
        let heights = everyState().map { HUDContentView.layout($0).size.height }
        let first = try #require(heights.first)
        #expect(heights.allSatisfy { $0 == first })
        // Padding plus the tile, and nothing else: 12 + 40 + 13 at scale 20.
        #expect(first == 65)
    }

    /// The primary number is the fixed point of the design — but the promise
    /// is narrower than it was. A tile-bearing state anchors its number behind
    /// padding, tile and one gap, none of which know how many context columns
    /// are present; the work state has no tile to measure from, and the
    /// distance between the two arrangements is what the transition animates.
    @Test("Within the states that wear a tile, the primary number never moves")
    func primaryValueIsAnchoredWithinTileBearingStates() throws {
        let origins = everyState()
            .filter { $0.symbol != nil }
            .map { HUDContentView.layout($0).columns[0].valueOrigin.x }
        let first = try #require(origins.first)
        #expect(origins.count >= 3)
        #expect(origins.allSatisfy { $0 == first })
        #expect(first == 68)   // 14 leading pad + 40 tile + 14 gap
    }

    /// With no tile there is no visual weight to balance, so the asymmetric
    /// padding collapses and both sides get the content inset.
    @Test("The tileless pill starts at its content padding, in every work state")
    func theTilelessPillStartsAtItsContentPadding() throws {
        let origins = everyState()
            .filter { $0.symbol == nil }
            .map { HUDContentView.layout($0).columns[0].valueOrigin.x }
        let first = try #require(origins.first)
        #expect(origins.count >= 3)
        #expect(origins.allSatisfy { $0 == first })
        #expect(first == 18)   // 0.90 x 20, on both sides
    }

    /// The pill reads left to right in every corner of the screen. A HUD
    /// dragged to the right-hand corner is pinned there by its frame; nothing
    /// about its contents changes, so the tile stays on the leading edge.
    @Test("The tile leads, in the states that have one")
    func theTileLeadsWhenThereIsOne() {
        let tiled = everyState().filter { $0.symbol != nil }
        #expect(!tiled.isEmpty)
        for layout in tiled.map({ HUDContentView.layout($0) }) {
            #expect(layout.tile.minX == 14)
            #expect(layout.tile.maxX < layout.columns[0].x)
        }
    }

    /// The work state is the one the user is in for eleven hours a day, and a
    /// mark that never changes carries no information. The tile now belongs to
    /// the states that are events.
    @Test("Only a pause and a break wear a tile")
    func onlyTheBreakStatesWearATile() {
        #expect(built(.session, session: 2700).symbol == nil)
        #expect(built(.onBreak(.paused), breakSeconds: 150, before: 3133).symbol == "pause")
        #expect(built(.onBreak(.away), breakSeconds: 754, before: 3133).symbol == "coffee")
    }

    @Test("Work is two columns and no tile; a break is three and a tile")
    func theShapeOfEachState() {
        let work = HUDContentView.layout(built(.session, session: 2700))
        #expect(work.tile == .zero)
        #expect(work.columns.count == 2)
        #expect(work.rules.count == 1)

        let paused = HUDContentView.layout(built(.onBreak(.paused), breakSeconds: 150, before: 3133))
        #expect(paused.tile != .zero)
        #expect(paused.columns.count == 3)
        #expect(paused.rules.count == 2)
        #expect(paused.size.width > work.size.width)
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
        recoloured.accent = .rest
        #expect(recoloured != base)
        #expect(!recoloured.metricsDiffer(from: base))

        var reglyphed = base
        reglyphed.symbol = "coffee"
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
        }
    }

    @Test("A break keeps the session it interrupted, and the daily total can be turned off")
    func columnSets() {
        #expect(built(.session, session: 2700).columns.map(\.label)
            == [HUDStrings.work, HUDStrings.today])
        #expect(built(.onBreak(.away), breakSeconds: 754, before: 3133).columns.map(\.label)
            == [HUDStrings.restBreak, HUDStrings.work, HUDStrings.today])
        #expect(built(.onBreak(.paused), breakSeconds: 150, before: 3133).columns.first?.label
            == HUDStrings.paused)
        #expect(built(.session, session: 2700, today: 0).columns.map(\.label)
            == [HUDStrings.work])
    }

    // MARK: The once-a-second path

    /// The core performance promise, pinned where it is honest to pin it.
    ///
    /// A tick must be a redraw and nothing else: no re-measurement, no window
    /// work, no display link. Those are all downstream of one fact — that a
    /// tick changes neither the frames nor anything about the render state
    /// except the digits — and that fact is a pure one. A test that tried to
    /// assert "no AppKit call happened" would be testing AppKit.
    @Test("A tick moves the digits and nothing else")
    func aTickCannotMoveAnything() {
        let before = built(.session, session: 2700)
        let after = built(.session, session: 2701)

        #expect(after != before)
        #expect(!after.metricsDiffer(from: before))
        #expect(HUDContentView.layout(after) == HUDContentView.layout(before))

        let a = HUDContentView.renderState(for: before)
        let b = HUDContentView.renderState(for: after)
        #expect(a.size == b.size)
        #expect(a.tile == b.tile)
        #expect(a.rules == b.rules)
        #expect(zip(a.columns, b.columns).allSatisfy { x, y in
            var stripped = y
            stripped.value.string = x.value.string
            return stripped == x
        })
    }
}
