import AppKit
import CoreGraphics
import Foundation

/// Where the HUD sits, stored as an anchor rather than a point.
///
/// An absolute point does not survive a resolution change, the Dock being
/// hidden, a notch, or a display being unplugged and plugged back in. An anchor
/// plus a signed offset survives all of them.
///
/// The two axes are independent, and the horizontal one has three states rather
/// than two. That third state is the whole reason this is not simply a corner:
/// the pill changes width when a context column comes or goes, and it has to
/// grow in whichever direction leaves the user's chosen position undisturbed.
/// Against the left edge that means growing right; against the right edge,
/// growing left; and parked in the middle of the screen it means growing
/// **both ways at once**, so a HUD the user centred by hand stays centred
/// instead of sliding off the midline every time a break starts.
///
/// The screen is split into thirds to decide which of the three a dropped pill
/// belongs to — near enough to an edge is an edge, and everything else is the
/// middle.
struct HUDPlacement: Codable, Equatable, Sendable {

    enum Horizontal: String, Codable, Sendable, CaseIterable {
        case leading, centre, trailing
    }

    enum Vertical: String, Codable, Sendable, CaseIterable {
        case top, bottom
    }

    /// `CGDisplayCreateUUIDFromDisplayID`, which is stable across reboots and
    /// reconnections — unlike `CGDirectDisplayID`.
    var displayUUID: String
    var horizontal: Horizontal
    var vertical: Vertical
    /// Signed offset from the anchor: from the leading edge, from the trailing
    /// edge, or from the screen's midline, depending on `horizontal`.
    var dx: Double
    var dy: Double

    static let defaultInset: CGFloat = 12

    static func `default`(for screen: NSScreen?) -> HUDPlacement {
        HUDPlacement(displayUUID: HUDPlacement.uuid(of: screen) ?? "",
                     horizontal: .trailing,
                     vertical: .top,
                     dx: -Double(defaultInset),
                     dy: -Double(defaultInset))
    }

    /// Which way the pill's contents should read.
    ///
    /// Only a trailing anchor flips them. A leading anchor already pins the
    /// edge the tile sits against, and a centred pill pins neither edge — there
    /// is nothing for a mirrored arrangement to buy, and flipping it as the
    /// user dragged past the midline would be motion for its own sake.
    var mirrored: Bool { horizontal == .trailing }

    // MARK: Screens

    static func uuid(of screen: NSScreen?) -> String? {
        guard let number = screen?.deviceDescription[
            NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(CGDirectDisplayID(number.uint32Value))
        else { return nil }
        return CFUUIDCreateString(nil, cfUUID.takeRetainedValue()) as String
    }

    /// The stored display if it is still attached, otherwise the main one.
    var screen: NSScreen? {
        NSScreen.screens.first { HUDPlacement.uuid(of: $0) == displayUUID } ?? NSScreen.main
    }

    // MARK: Resolving

    func frame(for size: NSSize) -> NSRect {
        guard let screen else { return NSRect(origin: .zero, size: size) }
        return frame(for: size, in: screen.visibleFrame)
    }

    /// The arithmetic on its own, so it can be reasoned about — and tested —
    /// without a display attached.
    func frame(for size: NSSize, in visible: NSRect) -> NSRect {
        let x: CGFloat
        switch horizontal {
        case .leading:  x = visible.minX + dx
        case .centre:   x = visible.midX + dx - size.width / 2
        case .trailing: x = visible.maxX + dx - size.width
        }
        let y: CGFloat
        switch vertical {
        case .bottom: y = visible.minY + dy
        case .top:    y = visible.maxY + dy - size.height
        }
        return HUDPlacement.clamp(NSRect(x: x, y: y, width: size.width, height: size.height),
                                  to: visible)
    }

    /// Derives an anchor from a frame the user dragged to.
    static func from(frame: NSRect, on screen: NSScreen) -> HUDPlacement {
        var placement = from(frame: frame, in: screen.visibleFrame)
        placement.displayUUID = uuid(of: screen) ?? ""
        return placement
    }

    static func from(frame: NSRect, in visible: NSRect) -> HUDPlacement {
        let centre = NSPoint(x: frame.midX, y: frame.midY)
        let third = visible.width / 3

        let horizontal: Horizontal
        let dx: CGFloat
        if centre.x < visible.minX + third {
            horizontal = .leading
            dx = frame.minX - visible.minX
        } else if centre.x > visible.maxX - third {
            horizontal = .trailing
            dx = frame.maxX - visible.maxX
        } else {
            horizontal = .centre
            dx = frame.midX - visible.midX
        }

        let vertical: Vertical = centre.y - visible.minY < visible.maxY - centre.y ? .bottom : .top
        let dy: CGFloat = vertical == .bottom ? frame.minY - visible.minY
                                              : frame.maxY - visible.maxY

        return HUDPlacement(displayUUID: "", horizontal: horizontal, vertical: vertical,
                            dx: Double(dx), dy: Double(dy))
    }

    static func clamp(_ frame: NSRect, to bounds: NSRect) -> NSRect {
        var f = frame
        f.origin.x = min(max(f.origin.x, bounds.minX), bounds.maxX - f.width)
        f.origin.y = min(max(f.origin.y, bounds.minY), bounds.maxY - f.height)
        return f
    }

    // MARK: Magnetism

    /// Pulls a dragged frame toward the screen edges and centre lines.
    ///
    /// Applied live during the drag rather than as a settling animation after
    /// the drop, so the HUD feels physically sticky instead of jumping once the
    /// mouse is released. Each axis snaps independently.
    static func snap(_ frame: NSRect, on screen: NSScreen, radius: CGFloat = 14) -> NSRect {
        snap(frame, in: screen.visibleFrame, radius: radius)
    }

    static func snap(_ frame: NSRect, in visible: NSRect, radius: CGFloat = 14) -> NSRect {
        var f = frame

        let xTargets: [CGFloat] = [visible.minX + defaultInset,
                                   visible.maxX - defaultInset - f.width,
                                   visible.midX - f.width / 2]
        let yTargets: [CGFloat] = [visible.minY + defaultInset,
                                   visible.maxY - defaultInset - f.height,
                                   visible.midY - f.height / 2]

        if let x = xTargets.min(by: { abs($0 - f.minX) < abs($1 - f.minX) }),
           abs(x - f.minX) <= radius {
            f.origin.x = x
        }
        if let y = yTargets.min(by: { abs($0 - f.minY) < abs($1 - f.minY) }),
           abs(y - f.minY) <= radius {
            f.origin.y = y
        }
        return clamp(f, to: visible)
    }

    // MARK: Persistence

    /// Reads the shape this struct had when it stored one of four corners.
    ///
    /// Decoding used to fail on a schema change, and a failed decode throws the
    /// user's HUD back to the default corner. The offsets mean exactly the same
    /// thing either way, so there is no reason to make anyone re-park it.
    private enum LegacyKeys: String, CodingKey { case corner }

    init(displayUUID: String, horizontal: Horizontal, vertical: Vertical,
         dx: Double, dy: Double) {
        self.displayUUID = displayUUID
        self.horizontal = horizontal
        self.vertical = vertical
        self.dx = dx
        self.dy = dy
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayUUID = try container.decode(String.self, forKey: .displayUUID)
        dx = try container.decode(Double.self, forKey: .dx)
        dy = try container.decode(Double.self, forKey: .dy)

        if let horizontal = try container.decodeIfPresent(Horizontal.self, forKey: .horizontal),
           let vertical = try container.decodeIfPresent(Vertical.self, forKey: .vertical) {
            self.horizontal = horizontal
            self.vertical = vertical
            return
        }

        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        switch try legacy.decodeIfPresent(String.self, forKey: .corner) {
        case "topLeft":     (horizontal, vertical) = (.leading, .top)
        case "bottomLeft":  (horizontal, vertical) = (.leading, .bottom)
        case "bottomRight": (horizontal, vertical) = (.trailing, .bottom)
        default:            (horizontal, vertical) = (.trailing, .top)
        }
    }
}
