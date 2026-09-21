import Testing
import Foundation
@testable import Elapse

/// The half of the number field that has no view: what a typed string means,
/// and where a press of the arrows lands.
@Suite("Number field format")
struct NumberFieldFormatTests {

    // MARK: Parsing

    @Test("Both decimal separators mean the same thing")
    func separators() {
        // The pause threshold is the one field with a fractional step, so it is
        // the one a numeric keypad will type a `.` into on a machine that shows
        // a `,`. Reading that as five instead of a half is a tenfold error with
        // no visible symptom beyond a pill behaving oddly.
        #expect(NumberFieldFormat.parse("0,5") == 0.5)
        #expect(NumberFieldFormat.parse("0.5") == 0.5)
    }

    @Test("The unit is tolerated, so re-typing over the whole field works")
    func unitIsStripped() {
        #expect(NumberFieldFormat.parse("45 min") == 45)
        #expect(NumberFieldFormat.parse(" 45 ") == 45)
    }

    @Test("Nothing that is not a number parses")
    func rejectsGarbage() {
        #expect(NumberFieldFormat.parse("") == nil)
        #expect(NumberFieldFormat.parse("abc") == nil)
        #expect(NumberFieldFormat.parse("min") == nil)
        #expect(NumberFieldFormat.parse("   ") == nil)
    }

    @Test("With both separators present the last one is the decimal point")
    func mixedSeparators() {
        #expect(NumberFieldFormat.parse("1.234,5") == 1234.5)
        #expect(NumberFieldFormat.parse("1,234.5") == 1234.5)
    }

    // MARK: Clamping

    @Test("A value outside the range is pulled to the nearest end")
    func clamps() {
        #expect(NumberFieldFormat.clamp(4, to: 5...180, decimals: 0) == 5)
        #expect(NumberFieldFormat.clamp(999, to: 5...180, decimals: 0) == 180)
        #expect(NumberFieldFormat.clamp(45, to: 5...180, decimals: 0) == 45)
    }

    @Test("Clamping rounds to the field's precision")
    func clampRounds() {
        #expect(NumberFieldFormat.clamp(2.34, to: 0.5...15, decimals: 1) == 2.3)
        #expect(NumberFieldFormat.clamp(2.34, to: 0.5...15, decimals: 0) == 2)
    }

    // MARK: Stepping

    @Test("A hand-typed value steps onto the grid, not off it")
    func steppingLandsOnTheGrid() {
        // 47 + 5 is 52, which is not a value the old Stepper could ever show.
        #expect(NumberFieldFormat.stepped(47, by: 5, in: 5...180, decimals: 0) == 50)
        #expect(NumberFieldFormat.stepped(47, by: -5, in: 5...180, decimals: 0) == 45)
    }

    @Test("A value already on the grid moves a whole step")
    func steppingFromTheGrid() {
        #expect(NumberFieldFormat.stepped(45, by: 5, in: 5...180, decimals: 0) == 50)
        #expect(NumberFieldFormat.stepped(45, by: -5, in: 5...180, decimals: 0) == 40)
    }

    @Test("Stepping stops at the ends rather than wrapping or overshooting")
    func steppingClamps() {
        #expect(NumberFieldFormat.stepped(180, by: 5, in: 5...180, decimals: 0) == 180)
        #expect(NumberFieldFormat.stepped(5, by: -5, in: 5...180, decimals: 0) == 5)
        #expect(NumberFieldFormat.stepped(0.5, by: -0.5, in: 0.5...15, decimals: 1) == 0.5)
    }

    @Test("A half-minute step stays on halves however far it is walked")
    func fractionalStepsDoNotDrift() {
        var value = 0.5
        for _ in 0..<29 {
            value = NumberFieldFormat.stepped(value, by: 0.5, in: 0.5...15, decimals: 1)
        }
        #expect(value == 15)
        #expect(NumberFieldFormat.stepped(2, by: 0.5, in: 0.5...15, decimals: 1) == 2.5)
    }

    @Test("Rounding keeps binary floating point out of UserDefaults")
    func rounding() {
        #expect(NumberFieldFormat.rounded(2.9000000000000004, decimals: 1) == 2.9)
    }

    // MARK: Display

    @Test("Trailing zeros are dropped, so whole minutes read as whole numbers")
    func formatting() {
        #expect(NumberFieldFormat.text(45, decimals: 0) == "45")
        #expect(NumberFieldFormat.text(2, decimals: 1) == "2")
    }

    @Test("The hour field pads to two digits")
    func hourPadding() {
        #expect(NumberFieldFormat.text(4, decimals: 0, minimumIntegerDigits: 2) == "04")
        #expect(NumberFieldFormat.text(11, decimals: 0, minimumIntegerDigits: 2) == "11")
    }

    @Test("What is typed survives a round trip through the field's own formatter")
    func roundTrip() {
        for value in [0.5, 2.0, 5.0, 45.0, 180.0] {
            let text = NumberFieldFormat.text(value, decimals: 1)
            #expect(NumberFieldFormat.parse(text) == value)
        }
    }
}
