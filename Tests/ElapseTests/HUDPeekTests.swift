import Testing
@testable import Elapse

/// The peek is the one place where the pill appears against the engine's own
/// judgement, so what it overrides — and what it leaves alone — is worth pinning
/// down. Time is a plain `Double` here, so none of this touches a clock.
@Suite("HUD peek")
struct HUDPeekTests {

    private let grace: Double = 3
    private let flash: Double = 4
    private let t0: Double = 1_000

    // MARK: Nothing held

    @Test("With nothing holding it, the engine has the last word")
    func idlePassesTheEngineThrough() {
        let peek = HUDPeek()

        #expect(peek.presentation(for: .hidden, latched: false, at: t0) == .hidden)
        #expect(peek.presentation(for: .session, latched: false, at: t0) == .session)
        #expect(peek.isActive(at: t0) == false)
    }

    @Test("With nothing holding it, the latch still silences the pill")
    func idleRespectsTheLatch() {
        let peek = HUDPeek()

        #expect(peek.presentation(for: .session, latched: true, at: t0) == .hidden)
    }

    @Test("With nothing holding it, an excluded app running hides every pill")
    func idleRespectsTheExclusion() {
        let peek = HUDPeek()

        #expect(peek.presentation(for: .session, latched: false, excluded: true, at: t0) == .hidden)
        #expect(peek.presentation(for: .onBreak(.away), latched: false, excluded: true, at: t0) == .hidden)
    }

    // MARK: Held

    @Test("A hold beats the exclusion and shows what the engine is saying")
    func holdBeatsTheExclusion() {
        var peek = HUDPeek()
        peek.hold(.menu)

        #expect(peek.presentation(for: .onBreak(.away), latched: false, excluded: true, at: t0) == .onBreak(.away))
    }

    @Test("A hold raises the pill before the threshold has been reached")
    func holdBeatsTheThreshold() {
        var peek = HUDPeek()
        peek.hold(.settings)

        #expect(peek.isActive(at: t0))
        #expect(peek.presentation(for: .hidden, latched: false, at: t0) == .session)
    }

    @Test("A hold beats the latch, and the latch survives the peek")
    func holdBeatsTheLatchWithoutClearingIt() {
        var peek = HUDPeek()
        peek.hold(.settings)
        #expect(peek.presentation(for: .session, latched: true, at: t0) == .session)

        peek.release(.settings, at: t0, grace: grace)
        // Still up through the grace, gone after it — and hidden because the
        // latch was never touched, not because the engine changed its mind.
        #expect(peek.presentation(for: .session, latched: true, at: t0 + 2.9) == .session)
        #expect(peek.presentation(for: .session, latched: true, at: t0 + 3.1) == .hidden)
    }

    @Test("A peek during a break shows the break, not a fictional session")
    func holdDuringABreakPassesTheBreakThrough() {
        var peek = HUDPeek()
        peek.hold(.menu)

        #expect(peek.presentation(for: .onBreak(.away), latched: false, at: t0) == .onBreak(.away))
        #expect(peek.presentation(for: .onBreak(.paused), latched: true, at: t0) == .onBreak(.paused))
    }

    // MARK: Flash

    @Test("A flash raises the pill with nothing holding it, and drops it again")
    func flashRaisesThePillAndExpires() {
        var peek = HUDPeek()
        peek.flash(at: t0, duration: flash)

        #expect(peek.holders.isEmpty)
        #expect(peek.presentation(for: .hidden, latched: false, at: t0) == .session)
        #expect(peek.isActive(at: t0 + 3.9))
        #expect(peek.isActive(at: t0 + 4.1) == false)
    }

    @Test("Asking again extends the glance and never cuts it short")
    func flashExtendsRatherThanRestarts() {
        var peek = HUDPeek()
        peek.flash(at: t0, duration: flash)
        // Two seconds in: the new deadline is further out, so it wins.
        peek.flash(at: t0 + 2, duration: flash)
        #expect(peek.isActive(at: t0 + 5.9))
        #expect(peek.isActive(at: t0 + 6.1) == false)

        // A shorter glance asked for during a longer one must not shorten it.
        peek.flash(at: t0 + 5, duration: 0.5)
        #expect(peek.isActive(at: t0 + 5.9))
    }

    @Test("A flash under a hold schedules nothing")
    func flashUnderAHoldIsANoOp() {
        var peek = HUDPeek()
        peek.hold(.settings)
        peek.flash(at: t0, duration: flash)

        // Still held, so still up — and with no deadline waiting to fire the
        // moment the settings window closes.
        #expect(peek.isActive(at: t0 + 100))
        #expect(peek.secondsUntilEnd(at: t0) == nil)

        peek.release(.settings, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 3.1) == false)
    }

    @Test("A flash beats the latch without clearing it")
    func flashBeatsTheLatchWithoutClearingIt() {
        var peek = HUDPeek()
        peek.flash(at: t0, duration: flash)

        #expect(peek.presentation(for: .session, latched: true, at: t0) == .session)
        #expect(peek.presentation(for: .session, latched: true, at: t0 + 4.1) == .hidden)
    }

    // MARK: Overlap

    @Test("The grace only starts once the last holder has let go")
    func overlappingHoldsDoNotStartTheGraceEarly() {
        var peek = HUDPeek()
        peek.hold(.settings)
        peek.hold(.menu)

        peek.release(.menu, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 10))
        #expect(peek.secondsUntilEnd(at: t0) == nil)

        peek.release(.settings, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 2.9))
        #expect(peek.isActive(at: t0 + 3.1) == false)
    }

    @Test("A pointer on the pill outlives the menu it opened")
    func hoverOutlivesTheContextMenu() {
        var peek = HUDPeek()
        // Right-clicking the pill means the pointer is already on it, so both
        // holds are down at once.
        peek.hold(.hover)
        peek.hold(.contextMenu)

        // The pointer slides off the pill and onto the menu while it is open.
        peek.release(.hover, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 100))

        peek.release(.contextMenu, at: t0 + 1, grace: grace)
        #expect(peek.isActive(at: t0 + 3.9))
        #expect(peek.isActive(at: t0 + 4.1) == false)
    }

    @Test("The same surface announcing itself twice leaves one hold")
    func holdsAreIdempotent() {
        var peek = HUDPeek()
        peek.hold(.settings)
        peek.hold(.settings)

        peek.release(.settings, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 3.1) == false)
    }

    @Test("Coming back during the grace cancels it")
    func reholdingClearsTheDeadline() {
        var peek = HUDPeek()
        peek.hold(.menu)
        peek.release(.menu, at: t0, grace: grace)
        #expect(peek.secondsUntilEnd(at: t0) == grace)

        peek.hold(.menu)
        #expect(peek.secondsUntilEnd(at: t0) == nil)
        #expect(peek.isActive(at: t0 + 100))
    }

    @Test("Releasing a surface that was never held changes nothing")
    func unpairedReleaseIsANoOp() {
        var peek = HUDPeek()
        peek.hold(.settings)

        peek.release(.menu, at: t0, grace: grace)
        #expect(peek.isActive(at: t0 + 100))
        #expect(peek.holders == [.settings])
    }

    @Test("Dropping every hold ends the peek now, and no callback revives it")
    func releaseAllEndsThePeekImmediately() {
        var peek = HUDPeek()
        peek.hold(.settings)
        peek.hold(.menu)

        peek.releaseAll()
        #expect(peek.isActive(at: t0) == false)
        #expect(peek.secondsUntilEnd(at: t0) == nil)

        // The window the user dismissed the pill from still closes afterwards.
        peek.release(.settings, at: t0, grace: grace)
        #expect(peek.isActive(at: t0) == false)
        #expect(peek.secondsUntilEnd(at: t0) == nil)
    }
}
