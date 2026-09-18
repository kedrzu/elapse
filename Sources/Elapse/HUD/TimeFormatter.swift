import Foundation

/// Turns seconds into the strings the HUD shows.
///
/// Two grammars, and the difference between them is the point. **A live counter
/// is a clock: `52:13`, `1:22:05`** — colons all the way up, seconds always
/// running, so a glance tells you it is still moving. **A settled total wears
/// its units: `4h 07m`** — nothing about it is ticking and the letters say so.
/// That is why the daily total needs no label of its own beyond its caption.
struct TimeFormatter: Sendable {

    var showSeconds: Bool = true

    func session(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let hours = s / 3600, minutes = (s % 3600) / 60, secs = s % 60

        guard showSeconds else {
            // No seconds asked for, so the clock loses its last field rather
            // than its shape.
            return hours >= 1 ? String(format: "%d:%02d", hours, minutes) : "\(minutes)m"
        }
        if hours >= 1 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// How long the break has run.
    ///
    /// Same grammar as the session, deliberately: the two numbers sit one above
    /// the other, and a second grammar would read as a second kind of quantity.
    /// What tells them apart is the colour and the glyph, not the punctuation.
    func breakElapsed(_ seconds: TimeInterval) -> String { session(seconds) }

    /// `nil` below a minute: a daily total of `0m` is noise, not information.
    func today(_ seconds: TimeInterval) -> String? {
        let s = max(0, Int(seconds.rounded(.down)))
        guard s >= 60 else { return nil }
        let hours = s / 3600, minutes = (s % 3600) / 60
        if hours >= 1 {
            // Zero-padded and united: `4h 07m`, never `4h7`. Still padded
            // because a digit that comes and goes changes the string's length,
            // and the pill would resize between `4h 7m` and `4h 12m`.
            return String(format: "%dh %02dm", hours, minutes)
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
