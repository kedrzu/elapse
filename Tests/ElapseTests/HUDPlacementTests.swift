import AppKit
import Testing
@testable import Elapse

/// The pill changes width when a context column comes or goes. These pin down
/// the promise that a resize never moves whatever the user actually aimed at —
/// the edge they parked it against, or the midline they centred it on.
///
/// All of it runs against a made-up `visibleFrame`, so there is no dependency
/// on which displays happen to be attached to the machine running the tests.
@Suite("HUD placement")
struct HUDPlacementTests {

    /// Deliberately not at the origin: an anchor that quietly assumes a screen
    /// starts at (0, 0) works on the built-in display and nowhere else.
    private let visible = NSRect(x: 100, y: 50, width: 1800, height: 1000)

    private let narrow = NSSize(width: 300, height: 65)
    private let wide = NSSize(width: 460, height: 65)

    private func placement(_ horizontal: HUDPlacement.Horizontal,
                           _ vertical: HUDPlacement.Vertical = .top,
                           dx: Double = -12, dy: Double = -12) -> HUDPlacement {
        HUDPlacement(displayUUID: "", horizontal: horizontal, vertical: vertical, dx: dx, dy: dy)
    }

    // MARK: Growing without moving

    @Test("Anchored left, the pill grows right and the left edge stays put")
    func leadingHoldsTheLeftEdge() {
        let anchor = placement(.leading, dx: 12)
        let small = anchor.frame(for: narrow, in: visible)
        let large = anchor.frame(for: wide, in: visible)

        #expect(small.minX == large.minX)
        #expect(small.minX == visible.minX + 12)
        #expect(large.maxX > small.maxX)
    }

    @Test("Anchored right, the pill grows left and the right edge stays put")
    func trailingHoldsTheRightEdge() {
        let anchor = placement(.trailing, dx: -12)
        let small = anchor.frame(for: narrow, in: visible)
        let large = anchor.frame(for: wide, in: visible)

        #expect(small.maxX == large.maxX)
        #expect(small.maxX == visible.maxX - 12)
        #expect(large.minX < small.minX)
    }

    /// The reason the horizontal axis has three states instead of two. A pill
    /// the user centred by hand has to grow both ways at once, or it slides off
    /// the midline every time a break starts.
    @Test("Centred, the pill grows both ways and stays on the midline")
    func centreHoldsTheMidline() {
        let anchor = placement(.centre, dx: 0)
        let small = anchor.frame(for: narrow, in: visible)
        let large = anchor.frame(for: wide, in: visible)

        #expect(small.midX == large.midX)
        #expect(small.midX == visible.midX)
        #expect(large.minX < small.minX)
        #expect(large.maxX > small.maxX)
    }

    @Test("A centred pill nudged off the midline keeps the offset it was given")
    func centreKeepsItsOffset() {
        let anchor = placement(.centre, dx: 40)
        #expect(anchor.frame(for: narrow, in: visible).midX == visible.midX + 40)
        #expect(anchor.frame(for: wide, in: visible).midX == visible.midX + 40)
    }

    @Test("The vertical axis holds its own edge while the pill changes height")
    func verticalHoldsItsEdge() {
        let tall = NSSize(width: 300, height: 90)

        let top = placement(.leading, .top, dy: -12)
        #expect(top.frame(for: narrow, in: visible).maxY == visible.maxY - 12)
        #expect(top.frame(for: tall, in: visible).maxY == visible.maxY - 12)

        let bottom = placement(.leading, .bottom, dy: 12)
        #expect(bottom.frame(for: narrow, in: visible).minY == visible.minY + 12)
        #expect(bottom.frame(for: tall, in: visible).minY == visible.minY + 12)
    }

    // MARK: Choosing an anchor

    @Test("The screen's thirds decide which anchor a dropped pill gets")
    func thirdsDecideTheAnchor() {
        func anchor(centredAt x: CGFloat) -> HUDPlacement.Horizontal {
            let frame = NSRect(x: x - narrow.width / 2, y: 500,
                               width: narrow.width, height: narrow.height)
            return HUDPlacement.from(frame: frame, in: visible).horizontal
        }

        // Thirds of 1800pt starting at x = 100: 100…700, 700…1300, 1300…1900.
        #expect(anchor(centredAt: 200) == .leading)
        #expect(anchor(centredAt: 699) == .leading)
        #expect(anchor(centredAt: 701) == .centre)
        #expect(anchor(centredAt: 1000) == .centre)
        #expect(anchor(centredAt: 1299) == .centre)
        #expect(anchor(centredAt: 1301) == .trailing)
        #expect(anchor(centredAt: 1800) == .trailing)
    }

    @Test("Above or below the middle decides the vertical anchor")
    func halvesDecideTheVerticalAnchor() {
        func anchor(centredAt y: CGFloat) -> HUDPlacement.Vertical {
            let frame = NSRect(x: 150, y: y - narrow.height / 2,
                               width: narrow.width, height: narrow.height)
            return HUDPlacement.from(frame: frame, in: visible).vertical
        }
        #expect(anchor(centredAt: 200) == .bottom)
        #expect(anchor(centredAt: 900) == .top)
    }

    /// Dropping the pill and resolving it again has to be the identity, or the
    /// HUD shifts by a few points every time the user lets go of it.
    @Test("Deriving an anchor and resolving it back lands on the same frame")
    func roundTrips() {
        let frames = [
            NSRect(x: 112, y: 975, width: 300, height: 65),          // hard left, top
            NSRect(x: 1588, y: 62, width: 300, height: 65),          // hard right, bottom
            NSRect(x: 850, y: 500, width: 300, height: 65),          // middle
            NSRect(x: 890, y: 900, width: 300, height: 65),          // middle, nudged
        ]
        for frame in frames {
            let anchor = HUDPlacement.from(frame: frame, in: visible)
            #expect(anchor.frame(for: frame.size, in: visible) == frame)
        }
    }

    // MARK: Persistence

    /// A failed decode throws the user's HUD back to the default corner. The
    /// offsets mean the same thing under the new scheme, so the old shape has
    /// to keep decoding.
    @Test("A placement stored as one of the old four corners still decodes")
    func legacyCornersDecode() throws {
        func decode(_ corner: String) throws -> HUDPlacement {
            let json = #"{"displayUUID":"abc","corner":"\#(corner)","dx":-12,"dy":-12}"#
            return try JSONDecoder().decode(HUDPlacement.self, from: Data(json.utf8))
        }

        #expect(try decode("topLeft").horizontal == .leading)
        #expect(try decode("topLeft").vertical == .top)
        #expect(try decode("bottomLeft").vertical == .bottom)
        #expect(try decode("topRight").horizontal == .trailing)
        #expect(try decode("bottomRight").horizontal == .trailing)
        #expect(try decode("bottomRight").vertical == .bottom)
        #expect(try decode("topRight").dx == -12)
        #expect(try decode("topRight").displayUUID == "abc")
    }

    @Test("A placement round-trips through its own encoding")
    func encodingRoundTrips() throws {
        let original = placement(.centre, .bottom, dx: 7, dy: 19)
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(HUDPlacement.self, from: data) == original)
    }

    // MARK: Entry

    /// The offset points *toward* the edge the pill came from: that is where it
    /// starts, and — the same vector, played backwards — where it leaves to.
    private func entry(_ frame: NSRect) -> NSSize {
        HUDPlacement.entryOffset(for: frame, in: visible, distance: 12, threshold: 48)
    }

    @Test("The default corner slides down from the top")
    func theDefaultCornerSlidesDownFromTheTop() {
        let frame = placement(.trailing, .top).frame(for: narrow, in: visible)
        #expect(entry(frame) == NSSize(width: 0, height: 12))
    }

    @Test("The nearest edge decides the axis")
    func theNearestEdgeWins() {
        // Hard against the left, a long way down from the top.
        let left = NSRect(x: visible.minX + 8, y: visible.minY + 400, width: 300, height: 65)
        #expect(entry(left) == NSSize(width: -12, height: 0))

        // Hard against the bottom, a long way in from either side.
        let bottom = NSRect(x: visible.minX + 700, y: visible.minY + 6, width: 300, height: 65)
        #expect(entry(bottom) == NSSize(width: 0, height: -12))

        let right = NSRect(x: visible.maxX - 308, y: visible.minY + 400, width: 300, height: 65)
        #expect(entry(right) == NSSize(width: 12, height: 0))
    }

    /// The default placement is a corner with equal insets on both axes, so a
    /// tie is the common case rather than the edge case. Vertical wins: it is
    /// the OSD idiom, and horizontal is the axis the pill grows along.
    @Test("A tie between the axes goes to the vertical")
    func aTieBetweenTheAxesGoesToTheVertical() {
        let corner = NSRect(x: visible.minX + 12, y: visible.maxY - 12 - 65,
                            width: 300, height: 65)
        #expect(entry(corner) == NSSize(width: 0, height: 12))
    }

    @Test("A pill far from every edge only fades")
    func aPillFarFromEveryEdgeOnlyFades() {
        let middle = NSRect(x: visible.midX - 150, y: visible.midY - 32, width: 300, height: 65)
        #expect(entry(middle) == .zero)
    }

    @Test("The threshold is exact")
    func theThresholdIsExact() {
        func topGap(_ gap: CGFloat) -> NSRect {
            NSRect(x: visible.midX - 150, y: visible.maxY - gap - 65, width: 300, height: 65)
        }
        #expect(entry(topGap(48)) == NSSize(width: 0, height: 12))
        #expect(entry(topGap(49)) == .zero)
    }

    /// `centre` says which way the pill grows, not which way it moves. A pill
    /// centred horizontally but parked at the top behaves exactly like one
    /// anchored to a corner at the same distance.
    @Test("A centred anchor is not special-cased")
    func aCentredAnchorIsNotSpecialCased() {
        let centred = placement(.centre, .top, dx: 0, dy: -12).frame(for: narrow, in: visible)
        let cornered = placement(.leading, .top, dx: 12, dy: -12).frame(for: narrow, in: visible)
        #expect(entry(centred) == entry(cornered))
        #expect(entry(centred) == NSSize(width: 0, height: 12))
    }

    @Test("A flush pill still slides, and an overhanging one is treated as flush")
    func flushAndOverhangingFrames() {
        let flush = NSRect(x: visible.midX - 150, y: visible.maxY - 65, width: 300, height: 65)
        #expect(entry(flush) == NSSize(width: 0, height: 12))

        let overhanging = NSRect(x: visible.midX - 150, y: visible.maxY - 40, width: 300, height: 65)
        #expect(entry(overhanging) == NSSize(width: 0, height: 12))
    }
}
