import AppKit

// Built by hand rather than with the SwiftUI `App` lifecycle: we want explicit
// control over the activation policy and no implicit main window.

let application = NSApplication.shared
application.setActivationPolicy(.accessory)

// An accessory app gets no main menu for free, and without one Cmd-Q and Cmd-W
// do not work at all — a classic trap.
let mainMenu = NSMenu()
let appMenuItem = NSMenuItem()
mainMenu.addItem(appMenuItem)

let appMenu = NSMenu()
appMenu.addItem(withTitle: "About Elapse",
                action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                keyEquivalent: "")
appMenu.addItem(.separator())
// Reachable only while the window is key — an accessory app has no menu bar of
// its own otherwise — which is exactly when ⌘, is expected to work. Targeted
// at nothing, so the action travels the responder chain to `AppDelegate`.
appMenu.addItem(withTitle: MenuBarStrings.history,
                action: #selector(AppDelegate.showHistoryWindow(_:)), keyEquivalent: "")
appMenu.addItem(withTitle: MenuBarStrings.settings,
                action: #selector(AppDelegate.showSettingsWindow(_:)), keyEquivalent: ",")
appMenu.addItem(.separator())
appMenu.addItem(withTitle: "Hide Elapse",
                action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
appMenu.addItem(.separator())
appMenu.addItem(withTitle: "Quit Elapse",
                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
appMenuItem.submenu = appMenu

let windowMenuItem = NSMenuItem()
let windowMenu = NSMenu(title: "Window")
windowMenu.addItem(withTitle: "Close",
                   action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
windowMenuItem.submenu = windowMenu
mainMenu.addItem(windowMenuItem)

application.mainMenu = mainMenu

// Says so out loud when this run is writing somewhere other than the real
// store. A process that quietly keeps a second set of books is worse than one
// that keeps none.
StorageLocation.announce()

let delegate = AppDelegate()
application.delegate = delegate

// Before the run loop starts, so a `pkill` that arrives during launch still
// finds a handler rather than killing the process outright.
TerminationSignals.install()

application.run()
