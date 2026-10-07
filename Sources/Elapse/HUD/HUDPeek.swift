import Foundation

/// The pill, on screen because something else is open.
///
/// The HUD earns its place after forty-five minutes, which leaves three quarters
/// of an hour in which the surfaces that *talk about* it — the settings window,
/// the menu bar's menu — have nothing to point at. Each raises the pill for as
/// long as it is up, and for a moment after. Two more holders are about the pill
/// itself rather than about another window: a pointer resting on it, and its own
/// context menu. Neither summons it; both refuse to let it leave.
///
/// A set of holders rather than a count. The menu can be opened from inside an
/// open settings window, so the two overlap freely; and AppKit will happily call
/// `present()` on a window that is already on screen, which under a counter
/// would leave a hold behind and the pill up for the rest of the day.
///
/// Every decision here is a function of (engine, latch, holders, now), so it
/// lives in a value type and is the only part of the peek that gets tested —
/// the same division `HUDPlacement` and `HUDModel` already make.
struct HUDPeek: Equatable, Sendable {

    /// Who is holding the pill up.
    enum Reason: Hashable, Sendable {
        case settings
        case menu
        /// The pointer has settled on the pill. Held by the same dwell that makes
        /// the pill grabbable, not by mere position — see `HUDController`.
        case hover
        /// The pill's own right-click menu is open.
        case contextMenu
    }

    private(set) var holders: Set<Reason> = []
    /// When the last holder let go, plus its grace. `nil` when nothing is pending.
    private var expiresAt: Double?

    func isActive(at now: Double) -> Bool {
        if !holders.isEmpty { return true }
        guard let expiresAt else { return false }
        return now < expiresAt
    }

    mutating func hold(_ reason: Reason) {
        holders.insert(reason)
        // Coming back during the grace cancels it: the pill was never going to
        // fade, so there is no deadline left to honour.
        expiresAt = nil
    }

    mutating func release(_ reason: Reason, at now: Double, grace: TimeInterval) {
        // Releasing something that was never held must not start a grace. That
        // is what makes `releaseAll()` safe: the "settings closed" callback
        // still arrives afterwards, and it has to be a no-op.
        guard holders.remove(reason) != nil else { return }
        if holders.isEmpty { expiresAt = now + grace }
    }

    /// A glance asked for out of nowhere: nobody is holding the pill, there is
    /// only a deadline. Relaunching Elapse from Spotlight is the one gesture that
    /// has no window to pair a hold with — it is over before the pill is up.
    ///
    /// `max` rather than assignment, so asking twice extends the glance instead of
    /// cutting a longer one short. Held means the pill is already up for a reason
    /// that outlives this, and a deadline underneath a hold is a deadline that
    /// would fire the moment the hold let go.
    mutating func flash(at now: Double, duration: TimeInterval) {
        guard holders.isEmpty else { return }
        expiresAt = max(expiresAt ?? 0, now + duration)
    }

    /// Drop every hold at once, grace included. For the one case that outranks a
    /// peek: the user asking, in as many words, for the pill to go away.
    mutating func releaseAll() {
        holders.removeAll()
        expiresAt = nil
    }

    /// Seconds until the peek ends on its own, or `nil` if it is still held or
    /// already over. The peek has exactly one deadline, which is why the timer
    /// watching it is one-shot.
    func secondsUntilEnd(at now: Double) -> TimeInterval? {
        guard holders.isEmpty, let expiresAt, now < expiresAt else { return nil }
        return expiresAt - now
    }

    /// What the pill shows, given what the engine says, whether the latch is
    /// down and whether an excluded app is running.
    ///
    /// A peek outranks all three silences. The engine's `.hidden` means "this
    /// session has not earned the pill yet", the latch means "not this session
    /// at all" and an excluded app means "not while I am watching this" — but
    /// the user has just opened the surface that asks the question the pill
    /// answers, so it answers it, and goes quiet again after. The latch itself
    /// is never written here: it is still in force when the peek ends.
    ///
    /// Anything the engine *is* saying passes through untouched, so a peek taken
    /// during a break shows the real break pill rather than a fictional session.
    func presentation(for engine: HUDPresentation, latched: Bool, excluded: Bool = false,
                      at now: Double) -> HUDPresentation {
        guard isActive(at: now) else { return latched || excluded ? .hidden : engine }
        return engine == .hidden ? .session : engine
    }
}
