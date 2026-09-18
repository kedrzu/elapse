import Testing
@testable import Elapse

@Suite("Time formatting")
struct TimeFormatterTests {

    @Test("Below an hour the session ticks in minutes and seconds")
    func sessionBelowAnHour() {
        let f = TimeFormatter()
        #expect(f.session(0) == "0:00")
        #expect(f.session(3133) == "52:13")
        #expect(f.session(3599) == "59:59")
    }

    /// A live counter stays a clock all the way up: the hours are one more
    /// field, not a change of notation.
    @Test("Past an hour the clock grows a field and keeps ticking")
    func sessionPastAnHour() {
        let f = TimeFormatter()
        #expect(f.session(3600) == "1:00:00")
        #expect(f.session(3877) == "1:04:37")
        #expect(f.session(9000) == "2:30:00")
        #expect(f.session(36000) == "10:00:00")
    }

    @Test("Without seconds the clock loses its last field, not its shape")
    func sessionWithoutSeconds() {
        let f = TimeFormatter(showSeconds: false)
        #expect(f.session(3133) == "52m")
        #expect(f.session(3877) == "1:04")
    }

    @Test("A daily total below a minute is hidden rather than shown as zero")
    func todayBelowAMinute() {
        #expect(TimeFormatter().today(59) == nil)
        #expect(TimeFormatter().today(60) == "1m")
    }

    @Test("The daily total zero-pads its minutes")
    func todayZeroPads() {
        let f = TimeFormatter()
        #expect(f.today(2820) == "47m")
        #expect(f.today(15120) == "4h 12m")
        #expect(f.today(14820) == "4h 07m")   // not 4h 7m
    }

    @Test("The width template replaces digits so same-shaped values measure alike")
    func widthTemplate() {
        #expect(TimeFormatter.widthTemplate(for: "52:13") == "00:00")
        #expect(TimeFormatter.widthTemplate(for: "1:04:37") == "0:00:00")
        #expect(TimeFormatter.widthTemplate(for: "4h 07m") == "0h 00m")
        #expect(TimeFormatter.widthTemplate(for: "10h 05") == "00h 00")
        #expect(TimeFormatter.widthTemplate(for: "47m") == "00m")
    }

    @Test("The menu bar counter is minutes only, and shows zero rather than nothing")
    func compactCounter() {
        #expect(TimeFormatter.compact(0) == "0m")
        #expect(TimeFormatter.compact(59) == "0m")
        #expect(TimeFormatter.compact(60) == "1m")
        #expect(TimeFormatter.compact(3133) == "52m")
        #expect(TimeFormatter.compact(3599) == "59m")
        #expect(TimeFormatter.compact(3600) == "1h00")
        #expect(TimeFormatter.compact(4980) == "1h23")
        #expect(TimeFormatter.compact(14820) == "4h07")   // not 4h7
    }

    /// The trap the static method exists to avoid. The HUD's counters tick in
    /// seconds by default; the menu bar is the one strip of screen the eye keeps
    /// returning to, and a digit changing there once a second is exactly the
    /// pull this app is built not to exert.
    @Test("The menu bar counter ignores the seconds setting entirely")
    func compactIgnoresSecondsSettings() {
        #expect(TimeFormatter().session(3877) == "1:04:37")
        #expect(TimeFormatter.compact(3877) == "1h04")
    }

    /// One grammar for both numbers: the break sits directly above the session
    /// it interrupted, and a second grammar would read as a second kind of
    /// quantity. Colour and glyph tell them apart, not punctuation.
    @Test("A break reads with the same grammar as a session")
    func breakElapsed() {
        let f = TimeFormatter()
        #expect(f.breakElapsed(0) == "0:00")
        #expect(f.breakElapsed(754) == "12:34")
        #expect(f.breakElapsed(36000) == "10:00:00")

        let quiet = TimeFormatter(showSeconds: false)
        #expect(quiet.breakElapsed(754) == "12m")
    }
}
