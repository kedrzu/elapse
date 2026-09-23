import AppKit
import Testing
@testable import Elapse

/// The controller keeps two beliefs about the pill — `isVisible`, which is what
/// it last decided, and the panel, which is what the window server is actually
/// doing — and every entrance is guarded by the first one. These pin down what
/// happens when the two come apart, which in use they did: the pill went missing
/// mid-session and stayed missing until the app was relaunched, while the
/// counters underneath it kept perfect time.
@Suite("HUD controller", .serialized)
@MainActor
struct HUDControllerTests {

    /// Never `StorageLocation.defaults`: this suite runs inside the real app
    /// bundle, and the real domain is the running instance's own preferences.
    private func controller() -> HUDController {
        let suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return HUDController(settings: Settings(defaults: defaults))
    }

    private func session(_ seconds: TimeInterval) -> EngineSnapshot {
        var snapshot = EngineSnapshot()
        snapshot.continuousWorkSeconds = seconds
        snapshot.todayActiveSeconds = seconds
        snapshot.presentation = .session
        return snapshot
    }

    @Test("A session past the threshold puts the pill on screen")
    func sessionShowsThePill() {
        let hud = controller()
        hud.apply(session(46 * 60), formatter: TimeFormatter())
        #expect(hud.panel.isVisible)
    }

    @Test("A pill taken off screen behind the controller's back comes back")
    func strandedPillReturns() {
        let hud = controller()
        hud.apply(session(46 * 60), formatter: TimeFormatter())
        #expect(hud.panel.isVisible)

        // What AppKit can do and this class cannot see: the window leaves,
        // `isVisible` goes on saying otherwise, and the threshold that put it
        // there has already fired and will not fire again.
        hud.panel.orderOut(nil)
        #expect(!hud.panel.isVisible)

        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())
        #expect(hud.panel.isVisible, "the next tick has to put the pill back")
    }

    /// Not against the frame read back after `apply`: the entrance starts one
    /// body-length off the anchor and walks in, so straight after the call the
    /// window is legitimately somewhere else. The anchor is the fixed point,
    /// which is what the repair has to land on.
    @Test("The repair restores the anchored frame, not wherever it was left")
    func strandedPillComesBackInPlace() {
        let hud = controller()
        hud.apply(session(46 * 60), formatter: TimeFormatter())

        hud.panel.orderOut(nil)
        hud.panel.setFrameOrigin(NSPoint(x: hud.panel.frame.minX - 400,
                                         y: hud.panel.frame.minY - 400))
        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())

        let anchored = HUDPlacement.default(for: NSScreen.main)
            .frame(for: hud.panel.frame.size)
        #expect(hud.panel.isVisible)
        #expect(hud.panel.frame.origin == anchored.origin)
    }

    /// The case caught on the live machine: AppKit is satisfied — the panel is
    /// ordered in, `isVisible` is true — and the window server draws it on no
    /// Space at all. Nothing short of a new window brings it back.
    @Test("A pill the window server has lost is replaced by a new window")
    func pillLostByTheWindowServerIsRebuilt() {
        let hud = controller()
        hud.strandedGrace = 0
        hud.windowServerShowsPanel = { _ in false }
        let lost = hud.panel!

        hud.apply(session(46 * 60), formatter: TimeFormatter())
        #expect(hud.panel === lost, "first sight is not proof: an order-front lands late")

        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())
        #expect(hud.panel !== lost)
        #expect(hud.panel.isVisible)
        #expect(!lost.isVisible, "the old window must not linger alongside the new one")
    }

    @Test("A disagreement shorter than the grace does not cost the window")
    func briefDisagreementIsForgiven() {
        let hud = controller()
        hud.strandedGrace = 60
        hud.apply(session(46 * 60), formatter: TimeFormatter())
        let original = hud.panel!

        var drawn = false
        hud.windowServerShowsPanel = { _ in drawn }
        hud.apply(session(46 * 60 + 1), formatter: TimeFormatter())
        drawn = true
        hud.apply(session(46 * 60 + 2), formatter: TimeFormatter())
        drawn = false
        hud.apply(session(46 * 60 + 3), formatter: TimeFormatter())

        #expect(hud.panel === original)
    }

    @Test("A pill the window server is drawing is never rebuilt")
    func healthyPillIsKept() {
        let hud = controller()
        hud.strandedGrace = 0
        hud.windowServerShowsPanel = { _ in true }
        hud.apply(session(46 * 60), formatter: TimeFormatter())
        let original = hud.panel!

        for second in 1...5 {
            hud.apply(session(46 * 60 + TimeInterval(second)), formatter: TimeFormatter())
        }
        #expect(hud.panel === original)
    }

    @Test("A hidden pill is not the window server's business")
    func hiddenPillIsNeverRebuilt() {
        let hud = controller()
        hud.strandedGrace = 0
        hud.windowServerShowsPanel = { _ in false }
        var quiet = EngineSnapshot()
        quiet.presentation = .hidden
        hud.apply(quiet, formatter: TimeFormatter())
        let original = hud.panel!

        quiet.continuousWorkSeconds = 61
        hud.apply(quiet, formatter: TimeFormatter())
        hud.apply(quiet, formatter: TimeFormatter())
        #expect(hud.panel === original)
        #expect(!hud.panel.isVisible)
    }

    @Test("A pill that is meant to be hidden is left alone")
    func hiddenPillStaysOff() {
        let hud = controller()
        var quiet = EngineSnapshot()
        quiet.continuousWorkSeconds = 60
        quiet.presentation = .hidden

        hud.apply(quiet, formatter: TimeFormatter())
        #expect(!hud.panel.isVisible)

        quiet.continuousWorkSeconds = 61
        hud.apply(quiet, formatter: TimeFormatter())
        #expect(!hud.panel.isVisible, "nothing may order in a pill below the threshold")
    }
}
