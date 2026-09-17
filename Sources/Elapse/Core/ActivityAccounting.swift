import Foundation

/// The credit arithmetic, kept pure and free of any state so it can be tested
/// as plain maths. This is the part of Elapse most likely to be subtly wrong,
/// so it is also the part with no dependencies at all.
enum ActivityAccounting {

    /// How many seconds of the window `(tPrev, tNow]` count as time at the computer.
    ///
    /// The naive rule — "if idle is below the pause threshold, add the whole
    /// delta" — over-credits badly whenever a tick is late: a tick observed 600
    /// seconds after the last one, with 600 seconds of idle, would add ten
    /// minutes of "work" for ten minutes of absence.
    ///
    /// Carrying the instant of the last input (`l = t - idle`) from *both* ends
    /// of the window lets us reconstruct what actually happened. Note that idle
    /// time below the pause threshold is deliberately credited as work — two
    /// minutes spent reading is not a break — so the grace tail is intentional.
    ///
    /// - Parameters:
    ///   - tPrev: monotonic time of the previous observation
    ///   - lPrev: instant of the last input, as observed at `tPrev`
    ///   - tNow: monotonic time of this observation
    ///   - lNow: instant of the last input, as observed at `tNow`
    ///   - pause: the idle grace period that still counts as work
    /// - Returns: credited seconds, never negative and never more than the
    ///   wall-clock length of the window.
    static func creditedSeconds(tPrev: Double, lPrev: Double,
                                tNow: Double, lNow: Double,
                                pause: Double) -> Double {
        guard tNow > tPrev else { return 0 }

        if lNow <= lPrev {
            // The last-input instant did not move, so there was provably no
            // input in this window. Credit only the tail of the grace period
            // that started with the older input.
            return max(0, min(tNow, lPrev + pause) - tPrev)
        }

        // At least one input happened, and the most recent was at `lNow`.
        // Grace following the older input, cut short by the new one:
        let graceTail = max(0, min(min(lPrev + pause, lNow), tNow) - tPrev)
        // The new input and its own grace period:
        let freshWork = max(0, min(tNow, lNow + pause) - max(lNow, tPrev))

        return min(graceTail + freshWork, tNow - tPrev)
    }

    /// The silent interval between the two known inputs. A gap at or beyond the
    /// break threshold means a break began *and ended* inside this window,
    /// which happens when a tick is delayed across someone's coffee.
    static func silentGap(lPrev: Double, lNow: Double) -> Double {
        max(0, lNow - lPrev)
    }
}
