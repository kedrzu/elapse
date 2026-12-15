import AppKit
import CoreText

/// The words in the menu, in the same idiom as `HUDStrings`.
///
/// Localised because this menu leads into a localised window, and an English
/// "Settings…" in front of a translated one is a seam the user meets before
/// anything else.
/// The pill's own menu borrows the same words, so the two never disagree.
enum MenuBarStrings {
    static let history = String(localized: "menu.history", defaultValue: "History…",
                                comment: "Menu bar item: open the window on History")
    static let settings = String(localized: "menu.settings", defaultValue: "Settings…",
                                 comment: "Menu bar item: open the Settings window")
    static let checkForUpdates = String(localized: "menu.checkForUpdates", defaultValue: "Check for Updates…",
                                        comment: "Menu bar item: check for a new version of Elapse")
    /// The same item once an update is waiting for a break: restart now instead.
    static func restartToUpdate(_ version: String) -> String {
        String(format: String(localized: "menu.restartToUpdate", defaultValue: "Restart to Update to %@",
                              comment: "Menu bar item: a downloaded update is waiting; restart now to install it. %@ is the version, e.g. 0.5.0"),
               version)
    }
    static let resetSession = String(localized: "menu.resetSession", defaultValue: "Start the session over",
                                     comment: "Menu bar item: zero the running session counter")
    static let quit = String(localized: "menu.quit", defaultValue: "Quit Elapse",
                             comment: "Menu bar item: quit the app")
    static let hideUntilNextSession = String(localized: "menu.hideUntilNextSession",
                                             defaultValue: "Hide until next session",
                                             comment: "Pill context menu: hide the pill until a new work session starts")
    static let resetPosition = String(localized: "menu.resetPosition",
                                      defaultValue: "Reset position",
                                      comment: "Pill context menu: move the pill back to its default place on screen")
}

/// A handle that also carries a number.
///
/// The menu bar item exists first so the window can be reached even while the
/// HUD is hidden — which, by design, is most of the day. A left click opens it
/// in one move; the menu, with the rarer actions and Quit, is a right click (or
/// a control-click) away, which is the convention menu bar utilities share.
/// Alongside that it shows the
/// running session, because the HUD says nothing for the first three quarters of
/// an hour and "how long have I been at this?" is askable before then.
///
/// At work the number stands alone. A glyph is there to say *which* number
/// this is, and work is what the bar shows all day — so the mark appears only
/// when the reading changes meaning: the pill's own `pause` bar for a pause,
/// its `coffee` cup for a break. The clock comes back only when the time is
/// switched off, because an item with neither has nothing left to click.
///
/// Two rules keep it from becoming a second ticking clock. It counts in minutes
/// and never in seconds: a digit changing once a second in the strip of screen
/// the eye returns to all day is precisely the pull the HUD exists to avoid. And
/// it stays an addition, never the channel — the bar is often hidden behind a
/// notch or auto-hide, so the HUD remains the only thing guaranteed to be seen.
///
/// The menu itself carries no numbers at all. It used to carry two, and they
/// were a worse copy of what the pill says better: minutes only, no break
/// context, no colour, and two surfaces to keep in agreement. Opening the menu
/// now raises the pill instead, which is where the reading belongs.
///
/// `NSObject` only because `NSMenuDelegate` refines `NSObjectProtocol`, which
/// Swift will not let a plain class conform to.
@MainActor
final class MenuBarController: NSObject {

    private var item: NSStatusItem?
    /// Zero reads as `0m`, which is the right thing to show before the first tick.
    private var lastSnapshot = EngineSnapshot()
    /// The last string actually pushed to the button, so repeat ticks are free.
    private var lastTitle: String?
    private var showsTime = true
    /// What is beside the number. `nil` before the first refresh, so a fresh
    /// button always gets its image set.
    private var lastGlyph: Glyph?
    /// Built once each. The bar refreshes often enough that rasterising a glyph
    /// per refresh would be waste, and all three are immutable.
    private lazy var sessionGlyph = MenuBarController.glyph()
    private lazy var pauseGlyph = MenuBarController.breakGlyph("pause", description: "Paused")
    private lazy var coffeeGlyph = MenuBarController.breakGlyph("coffee", description: "On a break")

    private enum Glyph { case none, clock, pause, coffee }
    /// Built once and lent to the item only for the length of a right click;
    /// an item that owns a menu opens it on every click, left ones included.
    private lazy var menu = buildMenu()
    /// Kept so its title can change between openings.
    private let updateItem = NSMenuItem()

    /// A left click: the window, or away with it if it is already in front.
    var onRequestOpenWindow: (() -> Void)?
    var onRequestHistory: (() -> Void)?
    var onRequestSettings: (() -> Void)?
    var onRequestResetSession: (() -> Void)?
    var onRequestQuit: (() -> Void)?
    /// The update item's title as of now, or `nil` for no item at all — a build
    /// whose updater never starts. A title and a closure rather than the
    /// updater's status: the menu has no business knowing what an update is,
    /// and `make menubar-preview` compiles this file without any of that.
    var updateItemTitle: (() -> String?)?
    var onRequestUpdate: (() -> Void)?
    /// Asked for a fresh reading just before the menu opens.
    var onWillOpenMenu: (() -> Void)?
    /// The menu popped up, and then went away.
    ///
    /// A pair, which is why it is these two callbacks and not `menuNeedsUpdate`:
    /// AppKit guarantees a close for every open, and a hold that is never
    /// released would leave the pill on screen for the rest of the day — the one
    /// failure this app cannot afford.
    var onMenuOpenChanged: ((Bool) -> Void)?

    func setVisible(_ visible: Bool) {
        if visible {
            guard item == nil else { return }
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            status.button?.font = MenuBarController.barFont()
            // `imageLeading`, not `imageLeft`: the glyph belongs before the
            // text in reading order, whichever way the system reads.
            status.button?.imagePosition = .imageLeading
            status.button?.imageHugsTitle = true
            status.button?.toolTip = "Elapse"
            status.button?.target = self
            status.button?.action = #selector(buttonClicked)
            status.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            item = status
            lastTitle = nil                 // a fresh button has nothing to match
            lastGlyph = nil
            refresh()
        } else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            lastTitle = nil
            lastGlyph = nil
        }
    }

    func setShowsTime(_ shows: Bool) {
        guard shows != showsTime else { return }
        showsTime = shows
        refresh()
    }

    func apply(_ snapshot: EngineSnapshot) {
        lastSnapshot = snapshot
        refresh()
    }

    /// The only place that touches the button.
    ///
    /// While the HUD is up the engine ticks once a second and every one of those
    /// ticks arrives here, but fifty-nine in sixty produce the same minute
    /// string. Comparing before assigning is what keeps the status bar from
    /// laying itself out sixty times a minute to redraw the same pixels.
    private func refresh() {
        guard let item, let button = item.button else { return }
        // On a break the session counter has been zeroed, so showing it would
        // put a bare `0m` in the bar where a number used to be. The break is
        // what is actually running; the glyph says which of the two this is.
        let onBreak = lastSnapshot.presentation.isBreak
        let seconds = onBreak ? lastSnapshot.breakSeconds : lastSnapshot.continuousWorkSeconds
        let title = showsTime ? TimeFormatter.compact(seconds) : ""
        let glyph: Glyph
        switch lastSnapshot.presentation {
        // The same split as the pill's `symbol(for:)`: only a pause has its
        // own mark, every other kind of break is the cup.
        case .onBreak(.paused): glyph = .pause
        case .onBreak: glyph = .coffee
        case .session, .hidden: glyph = title.isEmpty ? .clock : .none
        }
        guard title != lastTitle || glyph != lastGlyph else { return }
        lastTitle = title
        if glyph != lastGlyph {
            lastGlyph = glyph
            switch glyph {
            case .none: button.image = nil
            case .clock: button.image = sessionGlyph
            case .pause: button.image = pauseGlyph
            case .coffee: button.image = coffeeGlyph
            }
        }
        button.title = title
        button.imagePosition = glyph == .none ? .noImage : title.isEmpty ? .imageOnly : .imageLeading
        // Square is the standard glyph-only slot; with a title the item has to
        // measure itself, and coming back needs the square restored by hand.
        item.length = title.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
    }

    /// The menu bar's own font, with tabular figures bolted on.
    ///
    /// `menuBarFont(ofSize: 0)` rather than a system font at a guessed size:
    /// zero means "whatever the bar is currently using", which is what tracks
    /// the Larger Menu Bar accessibility setting and gets the baseline right
    /// without a hand-tuned offset. The monospaced-digit feature goes on through
    /// the descriptor because `monospacedDigitSystemFont` would throw the menu
    /// bar face away to get it. With it, `12m` and `13m` measure identically and
    /// the glyph only shifts when the digit *count* changes.
    private static func barFont() -> NSFont {
        let base = NSFont.menuBarFont(ofSize: 0)
        let descriptor = base.fontDescriptor.addingAttributes([
            .featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]
        ])
        return NSFont(descriptor: descriptor, size: 0) ?? base
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        // Actions only. The numbers live on the pill, which opening this menu
        // raises for as long as it is up.
        menu.addItem(withTitle: MenuBarStrings.history, action: #selector(history), keyEquivalent: "")
            .target = self
        menu.addItem(withTitle: MenuBarStrings.settings, action: #selector(settings), keyEquivalent: ",")
            .target = self
        updateItem.action = #selector(update)
        updateItem.target = self
        updateItem.isHidden = true
        menu.addItem(updateItem)
        menu.addItem(withTitle: MenuBarStrings.resetSession, action: #selector(resetSession), keyEquivalent: "")
            .target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: MenuBarStrings.quit, action: #selector(quit), keyEquivalent: "q")
            .target = self
        return menu
    }

    /// Which click this was decides between the window and the menu.
    ///
    /// The menu goes up by lending it to the item and clicking the button on
    /// the item's behalf, rather than through `popUp`: that is the path AppKit
    /// takes for an item that owns a menu, so the button highlights and the menu
    /// sits under it exactly as it always has — and the delegate's open/close
    /// pair, which holds the pill up, fires the same way.
    @objc private func buttonClicked() {
        guard let item, let button = item.button else { return }
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        guard wantsMenu else {
            onRequestOpenWindow?()
            return
        }
        item.menu = menu
        button.performClick(nil)
        item.menu = nil
    }

    @objc private func history() { onRequestHistory?() }
    @objc private func settings() { onRequestSettings?() }
    @objc private func resetSession() { onRequestResetSession?() }
    @objc private func update() { onRequestUpdate?() }
    @objc private func quit() { onRequestQuit?() }

    /// A template image, drawn rather than loaded: the menu bar wants a
    /// monochrome mask, not the app icon.
    ///
    /// It is the same clock the app icon is, cropped the way the 16 pt icon is
    /// cropped — dial, hands, and the bob still off to one side. The case cannot
    /// come with it: a filled silhouette in the menu bar would read as a blob,
    /// and a template image has no colour to tell brass from background.
    ///
    /// This is the only definition of the glyph. The icon tools under Tools/ do
    /// not emit a menu-bar asset — the previous pair, a hand-drawn one here and
    /// an SVG over in Design/, had already drifted into two different marks.
    /// `make menubar-preview` renders *this* function rather than a copy of it,
    /// which is why it is not private.
    static func glyph() -> NSImage {
        let side: CGFloat = 18
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let dial = NSPoint(x: rect.midX, y: rect.midY + 2.1)
            let dialRadius: CGFloat = 5.3

            NSColor.black.setStroke()
            NSColor.black.setFill()

            // The pendulum, drawn first so the rod runs out from under the dial.
            let swing = CGFloat.pi / 180 * (-90 + 22)
            let reach: CGFloat = 6.9
            let bob = NSPoint(x: dial.x + reach * cos(swing), y: dial.y + reach * sin(swing))
            // From the rim, not the centre: a template image carries only alpha,
            // so there is no way to hide the rod behind the dial — anything drawn
            // under it still counts as coverage and the dial goes solid.
            let rodStart = NSPoint(x: dial.x + (dialRadius - 0.3) * cos(swing),
                                   y: dial.y + (dialRadius - 0.3) * sin(swing))
            let rod = NSBezierPath()
            rod.move(to: rodStart)
            rod.line(to: bob)
            rod.lineWidth = 1.0
            rod.lineCapStyle = .round
            rod.stroke()
            NSBezierPath(ovalIn: NSRect(x: bob.x - 1.75, y: bob.y - 1.75,
                                        width: 3.5, height: 3.5)).fill()

            let face = NSBezierPath(ovalIn: NSRect(x: dial.x - dialRadius, y: dial.y - dialRadius,
                                                   width: dialRadius * 2, height: dialRadius * 2))
            face.lineWidth = 1.5
            face.stroke()

            // Hands at 10:09, the same pose as the icon.
            NSColor.black.setStroke()
            for (angle, length) in [(CGFloat.pi / 180 * 145, 2.5), (CGFloat.pi / 180 * 36, 3.6)] {
                let hand = NSBezierPath()
                hand.move(to: dial)
                hand.line(to: NSPoint(x: dial.x + length * cos(angle),
                                      y: dial.y + length * sin(angle)))
                hand.lineWidth = 1.2
                hand.lineCapStyle = .round
                hand.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A pause or break glyph: the pill's own Lucide SVG, as a template image.
    ///
    /// The same file the pill draws from, so the bar and the pill cannot pick
    /// different pictures for the same moment. A copy rather than the cached
    /// `NSImage` itself: `HUDIcons.vector` is shared with the pill, and flagging
    /// it as a template there would reach into the HUD's own rendering. The
    /// drawing handler re-runs per context, so it stays vector to the bar.
    static func breakGlyph(_ name: String, description: String) -> NSImage {
        guard let vector = HUDIcons.vector(name) else { return glyph() }
        let side: CGFloat = 16
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            vector.draw(in: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }
}

extension MenuBarController: NSMenuDelegate {

    /// With the HUD hidden the engine ticks once every fifteen seconds, so the
    /// cached snapshot can be that stale at the moment someone reaches for the
    /// menu. The rows it used to fill are gone, but the *button title* is on
    /// screen the whole time the menu is open, and a tick that rolls the minute
    /// over afterwards would resize the status item under an open menu. Take the
    /// fresh reading first.
    ///
    /// `menuNeedsUpdate` rather than `menuWillOpen` for exactly that reason: it
    /// runs before the menu is displayed rather than after tracking has begun.
    func menuNeedsUpdate(_ menu: NSMenu) {
        onWillOpenMenu?()
        // Asked at every opening: an update can arrive while the menu is
        // closed, and an item that read "Check for Updates…" once must not
        // keep saying so over a waiting one.
        if let title = updateItemTitle?() {
            updateItem.title = title
            updateItem.isHidden = false
        } else {
            updateItem.isHidden = true
        }
    }

    func menuWillOpen(_ menu: NSMenu) { onMenuOpenChanged?(true) }

    func menuDidClose(_ menu: NSMenu) { onMenuOpenChanged?(false) }
}
