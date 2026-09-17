import AppKit

/// A handle, not a display.
///
/// The menu bar item exists so Settings can be reached even while the HUD is
/// hidden — which, by design, is most of the day. It never shows the counter:
/// the menu bar is often hidden on a large display, so it cannot be the carrier
/// of information, and a second ticking clock would defeat the point of the
/// first one.
@MainActor
final class MenuBarController {

    private var item: NSStatusItem?

    var onRequestSettings: (() -> Void)?
    var onRequestResetSession: (() -> Void)?
    var onRequestQuit: (() -> Void)?

    func setVisible(_ visible: Bool) {
        if visible {
            guard item == nil else { return }
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            status.button?.image = MenuBarController.glyph()
            status.button?.toolTip = "Elapse"
            status.menu = buildMenu()
            item = status
        } else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",")
            .target = self
        menu.addItem(withTitle: "Reset Session", action: #selector(resetSession), keyEquivalent: "")
            .target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Elapse", action: #selector(quit), keyEquivalent: "q")
            .target = self
        return menu
    }

    @objc private func settings() { onRequestSettings?() }
    @objc private func resetSession() { onRequestResetSession?() }
    @objc private func quit() { onRequestQuit?() }

    /// A template image, drawn rather than loaded: the menu bar wants a
    /// monochrome mask, not the app icon. Kept in code so it stays in step with
    /// whichever icon concept is chosen.
    private static func glyph() -> NSImage {
        let side: CGFloat = 18
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            NSColor.black.setStroke()
            NSColor.black.setFill()
            for (radius, width) in [(7.0, 1.0), (4.4, 1.2)] {
                let path = NSBezierPath(ovalIn: NSRect(x: c.x - radius, y: c.y - radius,
                                                       width: radius * 2, height: radius * 2))
                path.lineWidth = width
                path.stroke()
            }
            NSBezierPath(ovalIn: NSRect(x: c.x - 2, y: c.y - 2, width: 4, height: 4)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
