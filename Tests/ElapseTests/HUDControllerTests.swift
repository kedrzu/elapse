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
