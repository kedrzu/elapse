import AppKit
import Testing
@testable import Elapse

/// The capsule's arithmetic: which square is which, how many columns, what
/// the numbers say and in what colour. Pure functions, no view.
@Suite("Output capsule")
@MainActor
struct OutputCapsuleTests {

    private func model(landed: Int = 4, landedNorm: Double? = 7,
                       stacks: Int = 6, stacksNorm: Double? = 7, prs: Int = 11,
                       lines: Bool = false, stale: TimeInterval? = nil,
                       scale: CGFloat = 20) -> OutputCapsuleModel {
        OutputCapsuleModel(landed: landed, landedNorm: landedNorm, stacks: stacks,
                           stacksNorm: stacksNorm, openedPRs: prs, added: 1300, deleted: 312,
                           showLines: lines, stale: stale.map(OutputStaleness.age), scale: scale)
    }

    // MARK: Squares

    @Test("The norm is rounded to whole squares; no norm draws none")
    func normSlots() {
        #expect(OutputCapsule.normSlots(nil) == 0)
        #expect(OutputCapsule.normSlots(7) == 7)
        #expect(OutputCapsule.normSlots(6.5) == 7)
        #expect(OutputCapsule.normSlots(6.4) == 6)
    }

    @Test("Done within the norm fills, past it lightens, the rest of the norm is outlined")
    func classification() {
        #expect(OutputCapsule.squares(count: 4, norm: 7)
                == [.filled, .filled, .filled, .filled, .empty, .empty, .empty])
        #expect(OutputCapsule.squares(count: 9, norm: 7)
                == Array(repeating: .filled, count: 7) + [.aboveNorm, .aboveNorm])
        #expect(OutputCapsule.squares(count: 0, norm: 7) == Array(repeating: .empty, count: 7))
        #expect(OutputCapsule.squares(count: 0, norm: nil).isEmpty)
        #expect(OutputCapsule.squares(count: 3, norm: nil) == [.aboveNorm, .aboveNorm, .aboveNorm])
    }

    @Test("Two squares to a column")
    func columnCount() {
        #expect(OutputCapsule.columns(slots: 0) == 0)
        #expect(OutputCapsule.columns(slots: 1) == 1)
        #expect(OutputCapsule.columns(slots: 7) == 4)
        #expect(OutputCapsule.columns(slots: 35) == 18)
    }

    @Test("Squares fill column by column, top first, and the band grows to the right")
    func fillOrder() {
        let layout = OutputCapsule.layout(model(landed: 35, stacks: 27, prs: 29))
        #expect(layout.squares.count == 35 + 27)
        let landed = Array(layout.squares.prefix(35))
        #expect(Set(landed.map(\.rect.minX)).count == 18)
        #expect(landed[0].rect.minX == landed[1].rect.minX)
        #expect(landed[0].rect.minY > landed[1].rect.minY, "the first square is the top one")
        #expect(landed[2].rect.minX > landed[0].rect.minX)
    }

    @Test("A bigger day is a wider capsule")
    func widensWithCount() {
        let ordinary = OutputCapsule.layout(model()).size.width
        let big = OutputCapsule.layout(model(landed: 35, stacks: 27, prs: 29)).size.width
        #expect(big > ordinary)
    }

    // MARK: Numbers

    @Test("Percent of the norm, only with something done and something to compare with")
    func percent() {
        #expect(OutputCapsule.percent(count: 4, norm: 7) == 57)
        #expect(OutputCapsule.percent(count: 35, norm: 7) == 500)
        #expect(OutputCapsule.percent(count: 7, norm: 7) == 100)
        #expect(OutputCapsule.percent(count: 0, norm: 7) == nil)
        #expect(OutputCapsule.percent(count: 4, norm: nil) == nil)
    }

    @Test("The percentage lights up at the norm and recedes below it")
    func percentColour() {
        let below = OutputCapsule.percentColor(99, kind: .landed, stale: false)
        let at = OutputCapsule.percentColor(100, kind: .landed, stale: false)
        #expect(below.alpha < 0.5)
        #expect(at.alpha == 1)
        #expect(OutputCapsule.percentColor(100, kind: .stacks, stale: false) != at)
        #expect(OutputCapsule.percentColor(150, kind: .landed, stale: true) == below)
    }

    @Test("Lines abbreviate past a thousand with the locale's separator")
    func lines() {
        let pl = Locale(identifier: "pl_PL")
        #expect(OutputCapsule.abbreviated(312, locale: pl) == "312")
        #expect(OutputCapsule.abbreviated(999, locale: pl) == "999")
        #expect(OutputCapsule.abbreviated(1300, locale: pl) == "1,3k")
        #expect(OutputCapsule.abbreviated(14_000, locale: pl) == "14k")
        #expect(OutputCapsule.abbreviated(9_960, locale: pl) == "10k")
        #expect(OutputCapsule.abbreviated(1300, locale: Locale(identifier: "en_US")) == "1.3k")
        #expect(OutputCapsule.addedText(1300, locale: pl) == "+1,3k")
        #expect(OutputCapsule.deletedText(1100, locale: pl) == "\u{2212}1,1k")
        #expect(OutputCapsule.deletedText(312, locale: pl) == "\u{2212}312")
    }

    @Test("The age reads in minutes below the hour, hours below the day, days past it")
    func age() {
        #expect(OutputCapsule.ageText(35 * 60) == "35 min")
        #expect(OutputCapsule.ageText(59 * 60 + 59) == "59 min")
        #expect(OutputCapsule.ageText(3600) == "1 h")
        #expect(OutputCapsule.ageText(3 * 3600 + 40 * 60) == "3 h")
        #expect(OutputCapsule.ageText(23 * 3600 + 59 * 60) == "23 h")
        #expect(OutputCapsule.ageText(86_400) == "1 d")
        #expect(OutputCapsule.ageText(2 * 86_400 + 5 * 3600) == "2 d")
    }

    @Test("The age in the model is rounded down to the unit its text shows")
    func shownAge() {
        #expect(OutputCapsule.shownAge(35 * 60 + 20) == 35 * 60)
        #expect(OutputCapsule.shownAge(3 * 3600 + 40 * 60) == 3 * 3600)
        #expect(OutputCapsule.shownAge(2 * 86_400 + 5 * 3600) == 2 * 86_400)
        for seconds: TimeInterval in [1800, 2000, 3599, 3600, 7000, 86_399, 86_400, 200_000] {
            #expect(OutputCapsule.ageText(OutputCapsule.shownAge(seconds))
                    == OutputCapsule.ageText(seconds))
        }
    }

    // MARK: Staleness

    private let polled = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("Grey only once thirty minutes have passed since the last good poll")
    func staleAfterThirtyMinutes() {
        let fresh = polled.addingTimeInterval(29 * 60 + 59)
        #expect(OutputCapsule.staleness(lastSuccess: polled, failing: true, now: fresh) == nil,
                "a failing poll alone greys nothing while the numbers are young")
        #expect(OutputCapsule.staleness(lastSuccess: polled, failing: false,
                                        now: polled.addingTimeInterval(30 * 60)) == .age(30 * 60))
        #expect(OutputCapsule.staleness(lastSuccess: polled, failing: true,
                                        now: polled.addingTimeInterval(3 * 3600 + 7)) == .age(3 * 3600))
        #expect(OutputCapsule.staleness(lastSuccess: polled, failing: false,
                                        now: polled.addingTimeInterval(-60)) == nil,
                "a clock set back is not an age")
    }

    @Test("Never a good poll: grey and cloud-only once one fails, normal while the first is in flight")
    func neverFetched() {
        #expect(OutputCapsule.staleness(lastSuccess: nil, failing: true, now: polled) == .neverFetched)
        #expect(OutputCapsule.staleness(lastSuccess: nil, failing: false, now: polled) == nil)
    }

    // MARK: Sections

    @Test("Lines appear only when asked for")
    func linesSection() {
        let without = OutputCapsule.layout(model())
        let with = OutputCapsule.layout(model(lines: true))
        #expect(!without.texts.contains { $0.string.hasPrefix("+") })
        #expect(with.texts.contains { $0.string.hasPrefix("+") })
        #expect(with.texts.contains { $0.string.hasPrefix("\u{2212}") })
        #expect(with.size.width > without.size.width)
        #expect(with.rules.count == without.rules.count + 1)
    }

    @Test("Stale greys every square and closes with the cloud and the age")
    func staleSection() {
        let layout = OutputCapsule.layout(model(stale: 3 * 3600))
        #expect(layout.icons.contains { $0.name == "cloud-off" })
        #expect(layout.texts.contains { $0.string == "3 h" })
        let grey: Set<CGFloat> = [0x40 / 255, 0x2E / 255]
        for square in layout.squares {
            let colour = square.style.fill ?? square.style.stroke!
            #expect(colour.red == 1 && colour.green == 1 && colour.blue == 1)
            #expect(grey.contains(colour.alpha))
        }
        #expect(!OutputCapsule.layout(model()).icons.contains { $0.name == "cloud-off" })
    }

    @Test("Never fetched greys the squares and closes with the cloud and no age")
    func neverFetchedSection() {
        var never = model()
        never.stale = .neverFetched
        let layout = OutputCapsule.layout(never)
        let fresh = OutputCapsule.layout(model())
        #expect(layout.icons.contains { $0.name == "cloud-off" })
        #expect(layout.texts.map(\.string) == fresh.texts.map(\.string), "no age text, nothing else added")
        #expect(layout.rules.count == fresh.rules.count + 1)
        #expect(layout.squares.map(\.style) == OutputCapsule.layout(model(stale: 3600)).squares.map(\.style))
    }

    @Test("No pull requests, no PR scale")
    func prScale() {
        #expect(OutputCapsule.layout(model()).icons.contains { $0.name == "git-pull-request" })
        #expect(!OutputCapsule.layout(model(landed: 0, stacks: 0, prs: 0))
            .icons.contains { $0.name == "git-pull-request" })
    }

    // MARK: Scale

    @Test("The capsule is as tall as the pill and scales with it", arguments: [12, 20, 28] as [CGFloat])
    func scales(_ scale: CGFloat) {
        let layout = OutputCapsule.layout(model(lines: true, stale: 3600, scale: scale))
        #expect(layout.size.height == HUDContentView.Metrics(scale: scale).height)
        #expect(layout.cornerRadius == HUDContentView.cornerRadius(scale: scale, size: layout.size))

        let base = OutputCapsule.layout(model(lines: true, stale: 3600, scale: 20)).size.width
        #expect(abs(layout.size.width - base * scale / 20) <= 2)
    }

    // MARK: Composition

    @Test("No capsule adds nothing to the panel")
    func panelWithoutCapsule() {
        let pill = NSSize(width: 211, height: 65)
        #expect(OutputCapsule.panelSize(pill: pill, capsuleSpan: OutputCapsule.span(nil)) == pill)
    }

    @Test("The capsule shows only with the integration on and a summary to show")
    func capsuleModel() {
        var today = DailyOutput.zero
        today.landed = 4
        today.stacks = 6
        today.openedPRs = 11
        today.landedAdded = 1300
        today.landedDeleted = 312
        today.landedWithoutSize = 2
        let summary = DailyOutputSummary(today: today, landedNorm: 7, stacksNorm: 5)

        #expect(HUDController.capsuleModel(summary, enabled: false, showLines: true, scale: 20) == nil)
        #expect(HUDController.capsuleModel(nil, enabled: true, showLines: true, scale: 20) == nil)

        let built = HUDController.capsuleModel(summary, enabled: true, showLines: true, scale: 24)
        #expect(built == OutputCapsuleModel(landed: 4, landedNorm: 7, stacks: 6, stacksNorm: 5,
                                            openedPRs: 11, added: 1300, deleted: 312,
                                            landedWithoutSize: 2, showLines: true,
                                            stale: nil, scale: 24))
    }
}
