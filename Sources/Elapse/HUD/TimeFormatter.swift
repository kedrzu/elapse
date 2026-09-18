import Foundation

/// Turns seconds into the two strings the HUD shows.
///
/// The grammar is deliberate and carries the whole unit system without a single
/// label: **a colon means the seconds are live, an `h` means hours.** The
/// session always has one or the other; the daily total always has the `h`. That
/// is why neither number needs to be labelled "today".
struct TimeFormatter: Sendable {

    var showSeconds: Bool = true
    /// Seconds keep ticking past the hour mark. Off by default: a ticking
    /// seconds digit is a motion attractor in peripheral vision, and it is most
    /// harmful exactly when the session is longest.
    var keepSecondsPastHour: Bool = false

    func session(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let hours = s / 3600, minutes = (s % 3600) / 60, secs = s % 60

        if hours >= 1 {
            if keepSecondsPastHour {
                return String(format: "%d:%02d:%02d", hours, minutes, secs)
            }
            return String(format: "%dh%02d", hours, minutes)
        }
        if showSeconds {
            return String(format: "%d:%02d", minutes, secs)
        }
        return "\(minutes)m"
    }

    /// `nil` below a minute: a daily total of `0m` is noise, not information.
    func today(_ seconds: TimeInterval) -> String? {
        let s = max(0, Int(seconds.rounded(.down)))
        guard s >= 60 else { return nil }
        let hours = s / 3600, minutes = (s % 3600) / 60
        if hours >= 1 {
            // Zero-padded: `4h07`, never `4h7`.
            return String(format: "%dh%02d", hours, minutes)
        }
        return "\(minutes)m"
    }

    /// Minutes and nothing finer, and never empty.
    ///
    /// Static because the menu bar does not read `showSeconds`: a digit that
    /// changes once a second, sitting in the one strip of screen the eye returns
    /// to all day, is exactly the pull the HUD is designed not to exert. Taking
    /// an instance would imply a setting reaches this, and none does.
    ///
    /// `0m` rather than an empty string — a counter that vanished during a break
    /// would shove every other icon in the bar sideways and back again.
    static func compact(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let hours = s / 3600, minutes = (s % 3600) / 60
        if hours >= 1 {
            return String(format: "%dh%02d", hours, minutes)
        }
        return "\(minutes)m"
    }

    /// How often the session string can change, so the scheduler knows whether
    /// a one-second tick is worth taking.
    func sessionChangesEverySecond(at seconds: TimeInterval) -> Bool {
        if seconds >= 3600 { return keepSecondsPastHour }
        return showSeconds
    }

    /// The widest string of the same shape.
    ///
    /// With tabular figures every digit has the same advance, so replacing the
    /// digits with zeroes gives a string that measures identically to any other
    /// value of the same form. Laying each field out in a slot of that width
    /// makes it mathematically impossible for the HUD to change width as the
    /// numbers roll over.
    static func widthTemplate(for text: String) -> String {
        String(text.map { $0.isNumber ? "0" : $0 })
    }
}
