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

    @Test("Past an hour the seconds stop and an h takes over from the colon")
    func sessionPastAnHour() {
        let f = TimeFormatter()
        #expect(f.session(3600) == "1h00")
        #expect(f.session(3877) == "1h04")
        #expect(f.session(9000) == "2h30")
    }

    @Test("Seconds can be kept past the hour for those who want them")
    func sessionWithSecondsForever() {
        let f = TimeFormatter(showSeconds: true, keepSecondsPastHour: true)
        #expect(f.session(3877) == "1:04:37")
    }

    @Test("Seconds can be turned off entirely")
    func sessionWithoutSeconds() {
        let f = TimeFormatter(showSeconds: false)
        #expect(f.session(3133) == "52m")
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
        #expect(f.today(15120) == "4h12")
        #expect(f.today(14820) == "4h07")   // not 4h7
    }

    @Test("The width template replaces digits so same-shaped values measure alike")
    func widthTemplate() {
        #expect(TimeFormatter.widthTemplate(for: "52:13") == "00:00")
        #expect(TimeFormatter.widthTemplate(for: "4h07") == "0h00")
        #expect(TimeFormatter.widthTemplate(for: "10h05") == "00h00")
        #expect(TimeFormatter.widthTemplate(for: "47m") == "00m")
    }

    @Test("The formatter knows when a one-second tick is worth taking")
    func tickNeed() {
        let f = TimeFormatter()
        #expect(f.sessionChangesEverySecond(at: 100))
        #expect(!f.sessionChangesEverySecond(at: 3600))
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

    /// The trap the static method exists to avoid: `session` consults
    /// `keepSecondsPastHour` before `showSeconds`, so turning seconds off is not
    /// enough on its own to keep a ticking digit out of the menu bar.
    @Test("The menu bar counter ignores the seconds settings entirely")
    func compactIgnoresSecondsSettings() {
        let loud = TimeFormatter(showSeconds: false, keepSecondsPastHour: true)
        #expect(loud.session(3877) == "1:04:37")
        #expect(TimeFormatter.compact(3877) == "1h04")
    }
}
