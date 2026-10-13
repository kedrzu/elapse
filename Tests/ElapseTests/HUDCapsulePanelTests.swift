import AppKit
import Testing
@testable import Elapse

/// The capsule lives in the pill's own window. With the integration off the
/// window must be exactly the pill; with it on, the pill plus the gap and the
/// capsule — and the two are only ever on screen together.
@Suite("HUD capsule panel", .serialized)
@MainActor
struct HUDCapsulePanelTests {

    private func controllerAndSettings(wallClock: any WallClock = SystemWallClock())
        -> (hud: HUDController, settings: Settings) {
        let suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let settings = Settings(defaults: defaults)
        return (HUDController(settings: settings, wallClock: wallClock), settings)
    }

    private func session(_ seconds: TimeInterval) -> EngineSnapshot {
        var snapshot = EngineSnapshot()
        snapshot.continuousWorkSeconds = seconds
        snapshot.todayActiveSeconds = seconds
        snapshot.presentation = .session
        return snapshot
    }

    private func pillSize(_ snapshot: EngineSnapshot, scale: CGFloat) -> NSSize {
        let model = HUDModel(scale: scale).build(snapshot, presentation: .session,
                                                 formatter: TimeFormatter())!
        return HUDContentView.layout(model).size
    }

    private var summary: DailyOutputSummary {
        var today = DailyOutput.zero
        today.landed = 4
        today.stacks = 6
        today.openedPRs = 11
        return DailyOutputSummary(today: today, landedNorm: 7, stacksNorm: 7)
    }

    @Test("With no capsule the panel is exactly the pill")
    func panelIsThePill() {
        let (hud, settings) = controllerAndSettings()
        let snapshot = session(46 * 60)
        hud.apply(snapshot, formatter: TimeFormatter())
        #expect(hud.panel.frame.size == pillSize(snapshot, scale: CGFloat(settings.fontSize)))

        // A summary with the integration switched off changes nothing.
        hud.applyOutput(summary)
        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())
        #expect(hud.panel.frame.size == pillSize(snapshot, scale: CGFloat(settings.fontSize)))
    }

    @Test("With a capsule the panel is the pill, the gap and the capsule")
    func panelHoldsBoth() {
        let (hud, settings) = controllerAndSettings()
        settings.githubEnabled = true
        hud.applyOutput(summary)
        let snapshot = session(46 * 60)
        hud.apply(snapshot, formatter: TimeFormatter())

        let scale = CGFloat(settings.fontSize)
        let pill = pillSize(snapshot, scale: scale)
        let capsule = HUDController.capsuleModel(summary, enabled: true, showLines: false, scale: scale)
        let expected = NSSize(width: pill.width + OutputCapsule.span(capsule), height: pill.height)
        #expect(hud.panel.frame.size == expected)
        #expect(hud.panel.glassHost?.capsule != nil)
    }

    /// From an idle frame, which is where a change made during the entrance or
    /// a drag lands once they let go.
    @Test("Switching the capsule off and on resizes the panel by exactly its span")
    func capsuleComesAndGoes() {
        let (hud, settings) = controllerAndSettings()
        settings.githubEnabled = true
        var quiet = EngineSnapshot()
        quiet.presentation = .hidden
        hud.apply(quiet, formatter: TimeFormatter())
        let alone = hud.panel.frame.size

        hud.applyOutput(summary)
        let capsule = HUDController.capsuleModel(summary, enabled: true, showLines: false,
                                                 scale: CGFloat(settings.fontSize))
        #expect(hud.panel.frame.size == NSSize(width: alone.width + OutputCapsule.span(capsule),
                                               height: alone.height))

        hud.applyOutput(nil)
        #expect(hud.panel.frame.size == alone)
    }

    @Test("The capsule scales with the text size")
    func capsuleScales() {
        let (hud, settings) = controllerAndSettings()
        settings.githubEnabled = true
        settings.fontSize = 28
        hud.applyOutput(summary)
        let snapshot = session(46 * 60)
        hud.apply(snapshot, formatter: TimeFormatter())

        let pill = pillSize(snapshot, scale: 28)
        let capsule = HUDController.capsuleModel(summary, enabled: true, showLines: false, scale: 28)
        #expect(hud.panel.frame.size == NSSize(width: pill.width + OutputCapsule.span(capsule),
                                               height: pill.height))
    }

    @Test("A rebuilt window takes the capsule with it")
    func rebuiltPanelKeepsTheCapsule() {
        let (hud, settings) = controllerAndSettings()
        settings.githubEnabled = true
        hud.applyOutput(summary)
        hud.strandedGrace = 0
        hud.windowServerShowsPanel = { _ in false }
        let lost = hud.panel!

        hud.apply(session(46 * 60), formatter: TimeFormatter())
        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())
        #expect(hud.panel !== lost)
        #expect(hud.panel.glassHost?.capsule != nil)
        #expect(hud.panel.frame.size.width > pillSize(session(46 * 60 + 1), scale: 20).width)
    }

    @Test("The capsule leaves with the pill")
    func capsuleHidesWithThePill() {
        let (hud, settings) = controllerAndSettings()
        settings.githubEnabled = true
        hud.applyOutput(summary)
        var quiet = EngineSnapshot()
        quiet.continuousWorkSeconds = 60
        quiet.presentation = .hidden
        hud.apply(quiet, formatter: TimeFormatter())
        #expect(!hud.panel.isVisible, "a summary alone never puts anything on screen")
    }

    // MARK: Stale data

    private let polled = Date.local(2026, 10, 13, 10, 0)

    /// A controller with the integration on, the pill on screen and the
    /// capsule fed one poll at `polled`.
    private func staleSetup(failing: Bool = true)
        -> (hud: HUDController, clock: FixedWallClock, capsule: OutputCapsuleView) {
        let clock = FixedWallClock(polled)
        let (hud, settings) = controllerAndSettings(wallClock: clock)
        settings.githubEnabled = true
        hud.apply(session(46 * 60), formatter: TimeFormatter())
        hud.applyOutput(summary, lastSuccess: polled, failing: failing)
        return (hud, clock, hud.panel.glassHost!.capsule!)
    }

    @Test("The capsule goes grey at thirty minutes by itself, and back to colour on a good poll")
    func greyAtThirtyMinutes() {
        let (hud, clock, capsule) = staleSetup()
        #expect(capsule.model?.stale == nil)

        clock.date = polled.addingTimeInterval(29 * 60 + 59)
        hud.refreshOutputAge()
        #expect(capsule.model?.stale == nil, "a failed poll greys nothing before thirty minutes")

        clock.date = polled.addingTimeInterval(30 * 60)
        hud.refreshOutputAge()
        #expect(capsule.model?.stale == .age(30 * 60), "no poll needed for the capsule to go grey")

        clock.date = polled.addingTimeInterval(41 * 60)
        hud.applyOutput(summary, lastSuccess: clock.date, failing: false)
        #expect(capsule.model?.stale == nil)
    }

    /// `OutputCapsuleView.retarget` is a no-op for an equal model — no layout,
    /// no redraw, no resize — so an unchanged model is an untouched capsule.
    @Test("The age moves on while stale, the model changing only when its text does")
    func ageMovesOnByItself() {
        let (hud, clock, capsule) = staleSetup()
        clock.date = polled.addingTimeInterval(35 * 60 + 10)
        hud.refreshOutputAge()
        let at35 = capsule.model
        #expect(at35?.stale == .age(35 * 60))

        clock.date = polled.addingTimeInterval(35 * 60 + 50)
        hud.refreshOutputAge()
        #expect(capsule.model == at35, "the same minute is the same text")

        clock.date = polled.addingTimeInterval(36 * 60)
        hud.refreshOutputAge()
        #expect(capsule.model?.stale == .age(36 * 60), "no poll needed for the age to move on")

        clock.date = polled.addingTimeInterval(3 * 3600 + 20 * 60)
        hud.refreshOutputAge()
        let at3h = capsule.model
        let size = hud.panel.frame.size
        #expect(at3h?.stale == .age(3 * 3600))
        clock.date = polled.addingTimeInterval(3 * 3600 + 59 * 60)
        hud.refreshOutputAge()
        #expect(capsule.model == at3h, "the same hour is the same text")
        #expect(hud.panel.frame.size == size)

        clock.date = polled.addingTimeInterval(2 * 86_400 + 3600)
        hud.refreshOutputAge()
        #expect(capsule.model?.stale == .age(2 * 86_400))
    }

    @Test("A fresh capsule is left alone on every tick")
    func freshCapsuleIsLeftAlone() {
        let (hud, clock, capsule) = staleSetup(failing: false)
        let model = capsule.model
        let size = hud.panel.frame.size
        for seconds: TimeInterval in [1, 60, 61, 10 * 60, 29 * 60 + 59] {
            clock.date = polled.addingTimeInterval(seconds)
            hud.refreshOutputAge()
            #expect(capsule.model == model)
        }
        #expect(hud.panel.frame.size == size)
    }

    @Test("Never a good poll: grey with the cloud alone once one fails, colour while the first is in flight")
    func neverFetched() {
        let clock = FixedWallClock(polled)
        let (hud, settings) = controllerAndSettings(wallClock: clock)
        settings.githubEnabled = true
        hud.applyOutput(summary, lastSuccess: nil, failing: false)
        let capsule = hud.panel.glassHost!.capsule!
        #expect(capsule.model?.stale == nil)

        hud.applyOutput(summary, lastSuccess: nil, failing: true)
        #expect(capsule.model?.stale == .neverFetched)

        clock.date = polled.addingTimeInterval(5 * 86_400)
        hud.refreshOutputAge()
        #expect(capsule.model?.stale == .neverFetched, "no age is ever invented")
    }
}
