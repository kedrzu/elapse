import AppKit
import Testing
@testable import Elapse

/// The transition, held still.
///
/// `HUDRenderState.interpolated` is the whole animation: one pure function from
/// two resting states and a number to the pixels in between. That is the point
/// of the type — everything here is a comparison of values, with no view, no
/// window, no display link and no wall clock anywhere near it.
///
/// Two claims matter more than the rest. **The endpoints are exact**, so a pill
/// at rest is never a frame of an animation. And **interpolating an
/// interpolation is continuous**, which is what makes a state change arriving
/// mid-transition impossible to see as a jump.
@Suite("HUD render state")
@MainActor
struct HUDRenderStateTests {

    private let scale: CGFloat = 20

    // MARK: Real states, built the real way

    private func built(_ presentation: HUDPresentation,
                       session: TimeInterval = 0,
                       today: TimeInterval = 14820,
                       breakSeconds: TimeInterval = 0,
                       before: TimeInterval = 0) -> HUDRenderState {
        var snapshot = EngineSnapshot()
        snapshot.continuousWorkSeconds = session
        snapshot.todayActiveSeconds = today
        snapshot.breakSeconds = breakSeconds
        snapshot.sessionBeforeBreak = before

        let builder = HUDModel(scale: scale, showsTodayTotal: true)
        return HUDContentView.renderState(
            for: builder.build(snapshot, presentation: presentation,
                               formatter: TimeFormatter())!)
    }

    private var work: HUDRenderState { built(.session, session: 3133) }
    private var paused: HUDRenderState { built(.onBreak(.paused), breakSeconds: 150, before: 3133) }
    private var away: HUDRenderState { built(.onBreak(.away), breakSeconds: 754, before: 3133) }
    private var lonely: HUDRenderState { built(.session, session: 2700, today: 0) }

    private func everyState() -> [HUDRenderState] { [work, paused, away, lonely] }

    private func column(_ state: HUDRenderState, _ id: String) -> HUDRenderState.Column? {
        state.columns.first { $0.id == id }
    }

    // MARK: The endpoints

    /// A resting pill must be its own designed arrangement to the last point —
    /// not a rounding of one. Everything present at an end is reproduced
    /// exactly there; everything that belongs to the other end is invisible.
    private func expectEndpointsExact(_ a: HUDRenderState, _ b: HUDRenderState,
                                      _ line: Int = #line) {
        for (t, end, other) in [(CGFloat(0), a, b), (CGFloat(1), b, a)] {
            let frame = HUDRenderState.interpolated(from: a, to: b, t: t)
            #expect(frame.size == end.size, "size at t = \(t), line \(line)")
            #expect(frame.cornerRadius == end.cornerRadius)
            #expect(frame.stroke == end.stroke)
            // A tile on its way out still exists at t = 1, at opacity zero —
            // it is invisible, not absent, which is what lets the next
            // transition pick it up mid-fade.
            #expect((frame.tile?.opacity ?? 0) == (end.tile == nil ? 0 : 1))
            if let tile = end.tile {
                #expect(frame.tile?.rect == tile.rect)
                #expect(frame.tile?.radius == tile.radius)
                #expect(frame.tile?.fill == tile.fill)
                #expect(frame.tile?.icons.filter { $0.opacity > 0 }.map(\.name)
                        == tile.icons.map(\.name))
            }

            for expected in end.columns {
                let actual = column(frame, expected.id)
                #expect(actual?.opacity == 1, "\(expected.id) at t = \(t), line \(line)")
                #expect(actual?.value.origin == expected.value.origin)
                #expect(actual?.label.origin == expected.label.origin)
                #expect(actual?.value.fontSize == expected.value.fontSize)
                #expect(actual?.value.face == expected.value.face)
                #expect(actual?.value.color == expected.value.color)
            }
            let foreign = Set(other.columns.map(\.id)).subtracting(end.columns.map(\.id))
            for id in foreign {
                #expect(column(frame, id)?.opacity == 0, "\(id) at t = \(t), line \(line)")
            }
            #expect(frame.rules.count >= end.rules.count)
            for (index, rule) in end.rules.enumerated() {
                #expect(frame.rules[index].rect == rule.rect)
                #expect(frame.rules[index].opacity == 1)
            }
        }
    }

    @Test("Both endpoints are the resting pill, exactly")
    func endpointsAreExact() {
        expectEndpointsExact(work, paused)
        expectEndpointsExact(paused, work)
        expectEndpointsExact(paused, away)
    }

    /// An invariant that only holds for the pair a test happened to pick is not
    /// an invariant. Every ordered pair of the states the pill actually has.
    @Test("Every ordered pair of real states has exact endpoints")
    func everyStatePairIsExactAtItsEnds() {
        let states = everyState()
        for a in states.indices {
            for b in states.indices where a != b {
                expectEndpointsExact(states[a], states[b])
            }
        }
    }

    @Test("t outside 0…1 is clamped rather than extrapolated")
    func tIsClamped() {
        #expect(HUDRenderState.interpolated(from: work, to: paused, t: -3)
                == HUDRenderState.interpolated(from: work, to: paused, t: 0))
        #expect(HUDRenderState.interpolated(from: work, to: paused, t: 7)
                == HUDRenderState.interpolated(from: work, to: paused, t: 1))
    }

    // MARK: Identity

    /// `PRACA` is one column that changes rank, not two columns swapping
    /// places. Matching on the label is what makes that true.
    @Test("A column's identity is its label")
    func identityIsTheColumnLabel() {
        let mid = HUDRenderState.interpolated(from: work, to: paused, t: 0.5)
        #expect(mid.columns.filter { $0.id == HUDStrings.work }.count == 1)
        #expect(mid.columns.map(\.id).sorted()
                == [HUDStrings.paused, HUDStrings.work, HUDStrings.today].sorted())
    }

    @Test("The surviving column shrinks and recolours on its way to secondary")
    func aSurvivingColumnShrinksAndRecolours() throws {
        let from = try #require(column(work, HUDStrings.work))
        let to = try #require(column(paused, HUDStrings.work))
        #expect(from.value.fontSize == 20)
        #expect(to.value.fontSize == 13)

        var previous = from.value.fontSize
        for step in 1...10 {
            let t = CGFloat(step) / 10
            let live = try #require(
                column(HUDRenderState.interpolated(from: work, to: paused, t: t), HUDStrings.work))
            #expect(live.value.fontSize <= previous)
            previous = live.value.fontSize
        }

        let mid = try #require(
            column(HUDRenderState.interpolated(from: work, to: paused, t: 0.5), HUDStrings.work))
        #expect(mid.value.color != from.value.color)
        #expect(mid.value.color != to.value.color)
        #expect(mid.value.color.red > min(from.value.color.red, to.value.color.red))
        #expect(mid.value.color.red < max(from.value.color.red, to.value.color.red))
    }

    /// There is no face between Regular and Medium, so the weight takes the
    /// nearer end while the size runs continuously underneath it.
    @Test("The face switches at the midpoint")
    func theFaceSwitchesAtTheMidpoint() throws {
        func face(_ t: CGFloat) throws -> HUDRenderState.Face {
            try #require(column(HUDRenderState.interpolated(from: work, to: paused, t: t),
                                HUDStrings.work)).value.face
        }
        #expect(try face(0.49) == .counter(medium: true))
        #expect(try face(0.5) == .counter(medium: false))
    }

    // MARK: The row moves as one body

    /// A new column must not fade in on top of the column still travelling
    /// across that spot. It enters from outside the leading edge instead,
    /// offset by exactly as far as the survivors move, so the row translates
    /// rigidly.
    @Test("A new column enters from outside the leading edge")
    func aNewColumnEntersFromOutsideTheLeadingEdge() throws {
        let travel = try #require(column(paused, HUDStrings.work)).value.origin.x
            - #require(column(work, HUDStrings.work)).value.origin.x
        #expect(travel > 0)

        let start = try #require(
            column(HUDRenderState.interpolated(from: work, to: paused, t: 0), HUDStrings.paused))
        let end = try #require(column(paused, HUDStrings.paused))
        #expect(start.value.origin.x == end.value.origin.x - travel)
        #expect(start.value.origin.x < 0)
        #expect(start.opacity == 0)
    }

    /// The failure this rule exists to prevent: two half-transparent numbers on
    /// the same pixels. Sampled across the whole transition, in both
    /// directions, no two legible columns may overlap horizontally.
    @Test("Nothing ever passes through anything else")
    func nothingPassesThroughAnythingElse() {
        func extent(_ text: HUDRenderState.Text) -> ClosedRange<CGFloat> {
            let width = HUDContentView.attributed(text.string,
                                                  font: text.face.font(size: text.fontSize),
                                                  tracking: text.tracking, color: .white)
                .size().width
            return text.origin.x...(text.origin.x + width)
        }

        for (a, b) in [(work, paused), (paused, work), (paused, away), (work, away)] {
            for step in 0...20 {
                let t = HUDEasing.easeInOut(CGFloat(step) / 20)
                let frame = HUDRenderState.interpolated(from: a, to: b, t: t)
                // Anything fainter than this is not yet legible as a number.
                let visible = frame.columns.filter { $0.opacity > 0.1 }
                for i in visible.indices {
                    for j in visible.indices where j > i {
                        let one = extent(visible[i].value)
                        let two = extent(visible[j].value)
                        #expect(!one.overlaps(two),
                                "\(visible[i].id) and \(visible[j].id) at t = \(t)")
                    }
                }
            }
        }
    }

    /// The crowded middle of the transition holds one legible arrangement, not
    /// two faint ones stacked on each other.
    @Test("Departures finish before arrivals begin")
    func departuresFinishBeforeArrivalsBegin() throws {
        // Leaving a break: PRZERWA goes, and the tile goes with it.
        let mid = HUDRenderState.interpolated(from: away, to: work, t: 0.55)
        #expect(column(mid, HUDStrings.restBreak)?.opacity == 0)
        #expect(mid.tile?.opacity == 0)

        // Entering one: nothing of the new arrangement has begun by the
        // moment the old one is gone.
        let entering = HUDRenderState.interpolated(from: work, to: away, t: 0.45)
        #expect(column(entering, HUDStrings.restBreak)?.opacity == 0)
        #expect(entering.tile?.opacity == 0)
        #expect(try #require(column(entering, HUDStrings.work)).opacity == 1)
    }

    // MARK: The tile

    @Test("The tile grows from its own centre rather than flying in")
    func theTileGrowsFromItsOwnCentre() throws {
        let start = try #require(
            HUDRenderState.interpolated(from: work, to: paused, t: 0).tile)
        let end = try #require(paused.tile)

        #expect(start.opacity == 0)
        #expect(start.rect.midX == end.rect.midX)
        #expect(start.rect.midY == end.rect.midY)
        #expect(start.rect.width < end.rect.width)
        #expect(start.rect.width == end.rect.width * 0.7)
        #expect(HUDRenderState.interpolated(from: work, to: paused, t: 1).tile == end)
    }

    /// No shape lies between a `pause` bar and a `coffee` cup, so the two share
    /// one box and trade opacity.
    @Test("Two glyphs cross-fade in the same box, each keeping its own baking")
    func theTileCrossFadesTwoBakedIcons() throws {
        let mid = try #require(HUDRenderState.interpolated(from: paused, to: away, t: 0.5).tile)
        #expect(mid.icons.count == 2)
        #expect(mid.icons.map(\.name) == ["pause", "coffee"])
        #expect(mid.icons[0].rect == mid.icons[1].rect)
        #expect(abs(mid.icons.map(\.opacity).reduce(0, +) - 1) < 0.0001)
    }

    /// The symbol cache is keyed `(name, side, colour)`. A tint that moved
    /// every frame would mint an entry per frame and undo the entire reason
    /// `HUDContentView` draws by hand.
    @Test("An icon's tint and baked size are never interpolated")
    func theIconTintIsNeverInterpolated() throws {
        let fromTint = try #require(paused.tile).icons[0].tint
        let toTint = try #require(away.tile).icons[0].tint
        #expect(fromTint != toTint)

        for step in 0...10 {
            let frame = HUDRenderState.interpolated(from: paused, to: away,
                                                    t: CGFloat(step) / 10)
            for icon in try #require(frame.tile).icons {
                #expect(icon.tint == fromTint || icon.tint == toTint)
                #expect(icon.bakedSide == 25)
            }
        }
    }

    // MARK: Rules and size

    @Test("Rules match by index, and a new one arrives beside the column it separates")
    func rulesMatchByIndex() {
        #expect(work.rules.count == 1)
        #expect(paused.rules.count == 2)

        let mid = HUDRenderState.interpolated(from: work, to: paused, t: 0.5)
        #expect(mid.rules.count == 2)
        #expect(mid.rules[0].opacity == 1)
        #expect(mid.rules[1].opacity > 0)
        #expect(mid.rules[1].opacity < 1)
        #expect(mid.rules[0].rect.minX > work.rules[0].rect.minX)
        #expect(mid.rules[0].rect.minX < paused.rules[0].rect.minX)
    }

    @Test("The size runs monotonically between the two sizes")
    func theSizeIsMonotonic() {
        var previous = work.size.width
        for step in 1...10 {
            let width = HUDRenderState.interpolated(from: work, to: paused,
                                                    t: CGFloat(step) / 10).size.width
            #expect(width >= previous)
            previous = width
        }
        #expect(previous == paused.size.width)
    }

    /// Core Text caches rasterised glyphs per size. A fractional size that is
    /// different on every frame misses that cache on every glyph of every
    /// frame — so interior sizes snap to half a point, and only the endpoints
    /// are exempt.
    @Test("Interior font sizes are quantised; the endpoints are not")
    func fontSizesAreQuantised() {
        for step in 1...19 {
            let frame = HUDRenderState.interpolated(from: work, to: paused,
                                                    t: CGFloat(step) / 20)
            for column in frame.columns {
                for size in [column.value.fontSize, column.label.fontSize] {
                    #expect((size * 2).truncatingRemainder(dividingBy: 1) == 0,
                            "\(size) at step \(step)")
                }
            }
        }
        // 8.5pt labels would be destroyed by a coarser step, and are exact at
        // the ends regardless.
        #expect(HUDRenderState.interpolated(from: work, to: paused, t: 1)
            .columns.allSatisfy { $0.label.fontSize == 8.5 })
    }

    // MARK: Re-targeting

    /// The proof that a state change arriving mid-flight cannot be seen as a
    /// jump: the next transition starts from the pixels already on screen, so
    /// position is continuous by construction. The single most important test
    /// in this file.
    @Test("Interpolating an interpolation is continuous")
    func interpolatingAnInterpolationIsContinuous() throws {
        let mid = HUDRenderState.interpolated(from: work, to: paused, t: 0.4)
        let handover = HUDRenderState.interpolated(from: mid, to: away, t: 0)

        #expect(handover.size == mid.size)
        #expect(handover.cornerRadius == mid.cornerRadius)
        #expect(handover.tile?.rect == mid.tile?.rect)
        #expect(handover.tile?.opacity == mid.tile?.opacity)

        for expected in mid.columns {
            let actual = try #require(column(handover, expected.id))
            #expect(actual.opacity == expected.opacity)
            #expect(actual.value.origin == expected.value.origin)
            #expect(actual.value.fontSize == expected.value.fontSize)
            #expect(actual.value.color == expected.value.color)
            #expect(actual.label.origin == expected.label.origin)
        }
    }

    /// Without this a run of re-targets — work, pause, break, back, inside two
    /// seconds — would accumulate invisible columns that every later frame
    /// then pays to lay out.
    @Test("Pruning drops the ghosts a re-target would otherwise accumulate")
    func pruningDropsGhosts() {
        let mid = HUDRenderState.interpolated(from: paused, to: work, t: 0.9)
        #expect(mid.columns.contains { $0.id == HUDStrings.paused })

        let pruned = mid.pruned(keeping: work)
        #expect(!pruned.columns.contains { $0.id == HUDStrings.paused })
        #expect(pruned.columns.map(\.id) == [HUDStrings.work, HUDStrings.today])
        #expect(pruned.tile == nil)

        // A ghost that is still visible is not a ghost.
        let early = HUDRenderState.interpolated(from: paused, to: work, t: 0.2)
        #expect(early.pruned(keeping: work).columns.contains { $0.id == HUDStrings.paused })
    }

    @Test("The stroke and the corner radius survive the tile going away")
    func theStrokeSurvivesTheTileGoingAway() {
        let mid = HUDRenderState.interpolated(from: paused, to: work, t: 0.5)
        #expect(mid.stroke == work.stroke)
        #expect(mid.strokeWidth == 1)
        #expect(mid.cornerRadius == work.cornerRadius)
        #expect(work.cornerRadius == paused.cornerRadius)
    }
}
