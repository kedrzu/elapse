import Foundation

/// Parsing, formatting and clamping for `NumberField`, with no view attached.
///
/// Split out because this is the half of the control that can be wrong in a way
/// nobody notices: a field that quietly reads `0,5` as five turns a two-minute
/// pause threshold into a thirty-second one, and the only symptom is a pill
/// that has started behaving oddly.
enum NumberFieldFormat {

    /// What the field shows at rest. Locale-aware, so a Polish machine reads
    /// `0,5`, and trailing zeros are dropped — whole minutes read as `45`.
    static func text(_ value: Double, decimals: Int, minimumIntegerDigits: Int = 1) -> String {
        value.formatted(.number
            .grouping(.never)
            .precision(.integerAndFractionLength(integerLimits: minimumIntegerDigits...,
                                                 fractionLimits: 0...decimals)))
    }

    /// What a typed string means, or `nil` for "not a number".
    ///
    /// Deliberately hand-rolled rather than `Double(_:format: .number)`: that
    /// strategy reads the *current* locale, so `0.5` typed on a numeric keypad
    /// fails on a Polish Mac and `0,5` is read as a grouping separator — five —
    /// on an English one. Silently being ten times off is the worst answer
    /// available here.
    ///
    /// Both separators are accepted, the unit is tolerated (`45 min`), and
    /// whitespace goes. Grouping separators are not handled and do not need to
    /// be: no field in this window goes past 180.
    static func parse(_ text: String) -> Double? {
        var kept = ""
        for character in text where character.isNumber
            || character == "," || character == "." || character == "-" {
            kept.append(character)
        }
        guard !kept.isEmpty else { return nil }

        // With both separators present the last one is the decimal point; the
        // other can only have been grouping.
        if let comma = kept.lastIndex(of: ","), let dot = kept.lastIndex(of: ".") {
            let decimal = comma > dot ? "," : "."
            let grouping = decimal == "," ? "." : ","
            kept = kept.replacingOccurrences(of: grouping, with: "")
            kept = kept.replacingOccurrences(of: decimal, with: ".")
        } else {
            kept = kept.replacingOccurrences(of: ",", with: ".")
        }

        return Double(kept)
    }

    static func clamp(_ value: Double, to range: ClosedRange<Double>, decimals: Int) -> Double {
        rounded(min(max(value, range.lowerBound), range.upperBound), decimals: decimals)
    }

    /// One press of `+` / `−` / an arrow key. `step` carries the direction.
    ///
    /// Walks the step grid anchored at the range's lower bound rather than
    /// adding to the current value, so a hand-typed 47 with a step of five goes
    /// to 50 and not to 52. A value already sitting on the grid moves a full
    /// step, which is what the `Stepper` this replaces did.
    static func stepped(_ value: Double, by step: Double,
                        in range: ClosedRange<Double>, decimals: Int) -> Double {
        let size = abs(step)
        guard size > 0 else { return clamp(value, to: range, decimals: decimals) }

        let position = (value - range.lowerBound) / size
        // The nudge keeps a value that is on the grid — but only to within
        // binary floating point — from counting as being just off it, which
        // would cost the press its first half-step.
        let epsilon = 1e-9
        let index = step > 0 ? (position + epsilon).rounded(.down) + 1
                             : (position - epsilon).rounded(.up) - 1

        return clamp(range.lowerBound + index * size, to: range, decimals: decimals)
    }

    /// Rounds a value to the field's precision. Keeps `2.9000000000000004` —
    /// which repeated `+= 0.1` reliably produces — out of UserDefaults.
    static func rounded(_ value: Double, decimals: Int) -> Double {
        let scale = pow(10.0, Double(decimals))
        return (value * scale).rounded() / scale
    }
}
