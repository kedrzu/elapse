//
//  RenderSettingsPreview.swift
//  Renders the real Settings window contents, so they can be looked at.
//
//  Run with:  make settings-preview
//  Output:    Tools/out/settings.png  (gitignored)
//
//  Same bargain as `RenderHUDPreview`: this hosts the app's own `SettingsView`
//  rather than a copy of it, so what comes out of here is what the window shows
//  or the tool is broken. It exists because the window is a hundred-odd points
//  taller than a screenshot is convenient for, and because the alternative —
//  launching the app to look at a layout — is a thing this repo has learned to
//  be careful about.
//
//  The window itself is not drawn: no titlebar, no shadow. What is being judged
//  here is the column.
//
//  One thing this cannot show: every native control in here — the switches, the
//  slider — draws in its inactive grey, because a bundle-less tool's window
//  never becomes key however hard it is asked. Spacing, type, colour and
//  wrapping are honest; the switch tint has to be looked at in the real app.
//

import AppKit
import SwiftUI

@MainActor
func renderSettings() throws {
    // A defaults suite of its own. This tool must not be able to touch either
    // the real preferences or the fast ones — it only needs somewhere for the
    // registered defaults to land.
    let suite = "dev.kedrzu.Elapse.preview"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let settings = Settings(defaults: defaults)

    let view = SettingsView(settings: settings, onChange: {}, onResetPosition: {})
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: .darkAqua)

    let width = SettingsMetrics.windowWidth
    let height = host.fittingSize.height
    host.frame = NSRect(x: 0, y: 0, width: width, height: height)

    // Hosted in a real window: an `NSHostingView` with no window has no
    // effective appearance, and every native control in here — the switches,
    // the slider, the text fields — would draw in Aqua over a dark card.
    let window = NSWindow(contentRect: host.frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    window.layoutIfNeeded()
    host.layoutSubtreeIfNeeded()

    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        fatalError("could not allocate a bitmap for the settings view")
    }
    host.cacheDisplay(in: host.bounds, to: rep)

    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("could not encode the preview")
    }
    let dir = URL(fileURLWithPath: "Tools/out", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try png.write(to: dir.appendingPathComponent("settings.png"))
    defaults.removePersistentDomain(forName: suite)
    print("Settings \(Int(width))×\(Int(height)) → Tools/out/settings.png")
}

@main
enum RenderSettingsPreview {
    static func main() throws {
        try MainActor.assumeIsolated {
            // No bundle here, so the app's own registration never runs. Same
            // code path, repo paths instead of resource URLs.
            let resources = URL(fileURLWithPath: "Sources/Elapse/Resources", isDirectory: true)
            HUDFonts.register((try? FileManager.default.contentsOfDirectory(
                at: resources.appendingPathComponent("Fonts"),
                includingPropertiesForKeys: nil)) ?? [])
            HUDIcons.searchPaths = [resources.appendingPathComponent("Icons")]
            try renderSettings()
        }
    }
}
