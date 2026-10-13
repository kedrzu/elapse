import AppKit
import Testing
@testable import Elapse

/// The capsule lives in the pill's own window. With the integration off the
/// window must be exactly the pill; with it on, the pill plus the gap and the
/// capsule — and the two are only ever on screen together.
@Suite("HUD capsule panel", .serialized)
@MainActor
struct HUDCapsulePanelTests {

    private func controllerAndSettings() -> (hud: HUDController, settings: Settings) {
        let suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let settings = Settings(defaults: defaults)
        return (HUDController(settings: settings), settings)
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
}
