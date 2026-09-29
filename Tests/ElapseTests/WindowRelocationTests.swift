import AppKit
import Testing
@testable import Elapse

/// Two made-up displays side by side, neither at the origin and of different
/// sizes, so nothing here depends on the monitors of the machine running it.
@Suite("Window carried over to another display")
struct WindowRelocationTests {

    private let laptop = NSRect(x: 0, y: 0, width: 1512, height: 944)
    private let monitor = NSRect(x: 1512, y: -200, width: 2560, height: 1415)

    @Test("A centred window arrives centred")
    func centredStaysCentred() {
        let frame = NSRect(x: 1512 + 720, y: -200 + 305, width: 1120, height: 805)
        let moved = WindowRelocation.frame(frame, from: monitor, onto: laptop)
        #expect(moved.size == NSSize(width: 1120, height: 805))
        #expect(moved.midX == laptop.midX)
        #expect(abs(moved.midY - laptop.midY) <= 1)
    }

    @Test("A window in a corner arrives in the same corner")
    func cornerStaysCorner() {
        let frame = NSRect(x: laptop.minX, y: laptop.maxY - 700, width: 900, height: 700)
        let moved = WindowRelocation.frame(frame, from: laptop, onto: monitor)
        #expect(moved.minX == monitor.minX)
        #expect(moved.maxY == monitor.maxY)
        #expect(moved.size == frame.size)
    }

    @Test("A window too big for the new display is cut down to it")
    func shrinksToFit() {
        let frame = NSRect(x: 1600, y: -100, width: 2000, height: 1200)
        let moved = WindowRelocation.frame(frame, from: monitor, onto: laptop)
        #expect(laptop.contains(moved))
        #expect(moved.size == laptop.size)
    }

    @Test("A window from a display that is gone arrives centred")
    func unknownSourceCentres() {
        let frame = NSRect(x: 9000, y: 9000, width: 1000, height: 700)
        let moved = WindowRelocation.frame(frame, from: nil, onto: laptop)
        #expect(laptop.contains(moved))
        #expect(moved.midX == laptop.midX)
    }
}
