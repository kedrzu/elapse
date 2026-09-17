import AppKit
import CoreGraphics
import Foundation

/// Where the HUD sits, stored as an anchor rather than an absolute point.
///
/// An absolute point does not survive a resolution change, the Dock being
/// hidden, a notch, or a display being unplugged and plugged back in. A corner
/// plus a signed offset survives all of them.
struct HUDPlacement: Codable, Equatable, Sendable {

    enum Corner: String, Codable, Sendable, CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    /// `CGDisplayCreateUUIDFromDisplayID`, which is stable across reboots and
    /// reconnections — unlike `CGDirectDisplayID`.
    var displayUUID: String
    var corner: Corner
    var dx: Double
    var dy: Double

    static let defaultInset: CGFloat = 12

    static func `default`(for screen: NSScreen?) -> HUDPlacement {
        HUDPlacement(displayUUID: HUDPlacement.uuid(of: screen) ?? "",
                     corner: .topRight,
                     dx: -Double(defaultInset),
                     dy: -Double(defaultInset))
    }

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
        let visible = screen.visibleFrame
        var origin = NSPoint.zero
        switch corner {
        case .topLeft:
            origin = NSPoint(x: visible.minX + dx, y: visible.maxY + dy - size.height)
        case .topRight:
            origin = NSPoint(x: visible.maxX + dx - size.width, y: visible.maxY + dy - size.height)
        case .bottomLeft:
            origin = NSPoint(x: visible.minX + dx, y: visible.minY + dy)
        case .bottomRight:
            origin = NSPoint(x: visible.maxX + dx - size.width, y: visible.minY + dy)
        }
        return HUDPlacement.clamp(NSRect(origin: origin, size: size), to: visible)
    }

    /// Derives an anchor from a frame the user dragged to, choosing whichever
    /// corner the HUD's centre is nearest.
    static func from(frame: NSRect, on screen: NSScreen) -> HUDPlacement {
        let visible = screen.visibleFrame
        let centre = NSPoint(x: frame.midX, y: frame.midY)
        let left = centre.x - visible.minX < visible.maxX - centre.x
        let bottom = centre.y - visible.minY < visible.maxY - centre.y

        let corner: Corner = left ? (bottom ? .bottomLeft : .topLeft)
                                  : (bottom ? .bottomRight : .topRight)
        let dx: CGFloat = left ? frame.minX - visible.minX : frame.maxX - visible.maxX
        let dy: CGFloat = bottom ? frame.minY - visible.minY : frame.maxY - visible.maxY

        return HUDPlacement(displayUUID: uuid(of: screen) ?? "",
                            corner: corner, dx: Double(dx), dy: Double(dy))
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
        let visible = screen.visibleFrame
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
}
