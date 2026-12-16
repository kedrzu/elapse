//
//  RenderWindowPreview.swift
//  Renders the real window — sidebar and either page — so it can be looked at.
//
//  Run with:  make settings-preview   → Tools/out/settings.png, settings-narrow.png,
//                                       settings-full-{idle,checking,ready,failed}.png
//             make history-preview    → Tools/out/history.png, history-narrow.png
//             make readme-images      → docs/images/hero.png, docs/images/history.png
//
//  Same bargain as `RenderHUDPreview`: this hosts the app's own `AppWindowView`
//  rather than a copy of it, so what comes out of here is what the window shows
//  or the tool is broken. Each page is drawn twice, at the default size and at
//  the minimum width, because the layout is what changes between them.
//  Settings is drawn four more times, tall enough to need no scrolling, once
//  per state of the UPDATES card — the last card, below the fold otherwise.
//  The updater is a made-up status, never Sparkle: this tool compiles without it.
//
//  History is fed a made-up September, built as events and passed through the
//  same `SessionHistory` the app uses — never the real log. Nothing here reads
//  or writes anything under Application Support.
//
//  `readme` draws the two images `README.md` shows, committed under
//  `docs/images/`: the pill over a desktop, and History at the default size.
//
//  Every image is drawn at 2×, whatever the display, so the pixel sizes are
//  fixed: a README image re-rendered on another Mac keeps its dimensions.
//
//  What this cannot show: the traffic lights (the window is borderless) and the
//  native switches and slider, which draw in their inactive grey because a
//  bundle-less tool's window never becomes key. Spacing, type, colour and
//  wrapping are honest.
//

import AppKit
import SwiftUI

struct PreviewClock: WallClock {
    var date: Date
    func now() -> Date { date }
    var timeZone: TimeZone { TimeZone(identifier: "Europe/Warsaw")! }
}

@MainActor
func previewEvents(calendar: Calendar) -> [SessionEvent] {
    func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }
    var events: [SessionEvent] = []
    func session(_ start: Date, minutes: Int) {
        events.append(SessionEvent(at: start, kind: .sessionStarted))
        let end = start.addingTimeInterval(Double(minutes) * 60)
        events.append(SessionEvent(at: end, kind: .breakStarted))
        events.append(SessionEvent(at: end, kind: .sessionEnded, seconds: Double(minutes) * 60, reason: "break"))
    }

    // The day `design.pen` draws, session for session.
    let monday: [(Int, Int, Int)] = [(10, 0, 54), (11, 5, 44), (11, 59, 57), (13, 4, 22), (14, 24, 16),
                                     (14, 50, 16), (15, 19, 4), (15, 59, 56), (17, 36, 40), (19, 10, 4),
                                     (22, 9, 3)]
    for (hour, minute, length) in monday { session(at(21, hour, minute), minutes: length) }

    // The rest of the month, in the sheet's totals.
    let totals: [Int: Int] = [1: 372, 2: 340, 3: 425, 4: 262, 5: 48, 7: 391, 8: 358, 9: 404,
                              10: 195, 11: 302, 13: 80, 14: 438, 15: 365, 16: 327, 17: 289,
                              18: 54, 19: 257, 20: 66, 22: 209, 23: 172, 24: 47]
    for (day, total) in totals {
        var left = total
        var clock = at(day, 9, 30)
        while left > 0 {
            let length = min(left, 50)
            session(clock, minutes: length)
            clock = clock.addingTimeInterval(Double(length + 12) * 60)
            left -= length
        }
    }
    return events
}

@MainActor
func render(tab: WindowTab, size: NSSize, name: String, in directory: String = "Tools/out",
            updateStatus: UpdateStatus = .idle(lastChecked: Date().addingTimeInterval(-12 * 60))) throws {
    let suite = "dev.kedrzu.Elapse.preview"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let settings = Settings(defaults: defaults)
    settings.excludedApps = [ExcludedApp(bundleID: "com.apple.Music", name: "Music"),
                             ExcludedApp(bundleID: "com.apple.TV", name: "TV")]

    let clock = PreviewClock(date: DateComponents(calendar: .init(identifier: .gregorian),
                                                  timeZone: TimeZone(identifier: "Europe/Warsaw"),
                                                  year: 2026, month: 9, day: 24, hour: 13, minute: 5).date!)
    let boundary = DayBoundary(dayStartHour: 4, wallClock: clock)
    let calendar = HistoryCalendar(boundary: boundary, firstWeekday: 2)
    let events = previewEvents(calendar: calendar.calendar)

    let history = HistoryModel(calendar: calendar, threshold: 2700, thresholdMinutes: 45,
                               loadEvents: { events })
    history.reload()
    history.setLive(WorkSession(start: clock.date.addingTimeInterval(-23 * 60 - 41),
                                end: clock.date, seconds: 23 * 60 + 41, isLive: true))
    history.select("2026-09-21")

    let model = AppWindowModel(tab: tab)
    var snapshot = EngineSnapshot()
    snapshot.continuousWorkSeconds = 23 * 60 + 41
    snapshot.todayActiveSeconds = 71 * 60
    snapshot.presentation = .session
    model.snapshot = snapshot
    model.formatter = settings.timeFormatter

    let updates = UpdatesModel(status: updateStatus, version: "0.4.2", isEnabled: true,
                               checkForUpdates: {}, installNow: {})
    let view = AppWindowView(model: model, history: history, settings: settings, updates: updates,
                             onSettingsChanged: {}, onResetPosition: {})
    try write(view, size: size, to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    defaults.removePersistentDomain(forName: suite)
}

/// The scale every image is drawn at, independent of the display's.
let outputScale: CGFloat = 2

/// Hosts `view` in a dark window and writes it as a PNG at `outputScale`.
@MainActor
func write(_ view: some View, size: NSSize, to url: URL) throws {
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: .darkAqua)
    host.frame = NSRect(origin: .zero, size: size)

    // Hosted in a real window: an `NSHostingView` with no window has no
    // effective appearance, and every native control in here would draw in
    // Aqua over a dark card.
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless],
                          backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    window.layoutIfNeeded()
    host.layoutSubtreeIfNeeded()

    // Sized by hand rather than by `bitmapImageRepForCachingDisplay`, which
    // follows the backing scale of whatever screen the window lands on.
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(size.width * outputScale),
                                     pixelsHigh: Int(size.height * outputScale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
        fatalError("could not allocate a bitmap for \(url.lastPathComponent)")
    }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("could not encode \(url.lastPathComponent)")
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try png.write(to: url)
    print("\(url.lastPathComponent) \(rep.pixelsWide)×\(rep.pixelsHigh) px → \(url.relativePath)")
}

/// The README's first image: the pill over a desktop, in the middle of a long
/// session. The backdrop is `PillPreview`'s stand-in wallpaper — its colours
/// are private there, so they are repeated here; the pill is the app's own
/// `HUDModel` and `HUDContentView`, with `PillPreview`'s glass and shadow.
struct HeroView: View {
    let model: HUDContentView.Model

    var body: some View {
        let state = HUDContentView.renderState(for: model)
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [Self.wallpaper(0x3B3F58), Self.wallpaper(0x2A2F3F), Self.wallpaper(0x6B4E4A)],
                           startPoint: UnitPoint(x: 0.62, y: 0), endPoint: UnitPoint(x: 0.38, y: 1))
            HeroPill(model: model)
                .frame(width: state.size.width, height: state.size.height)
                .background(Color(nsColor: HUDPalette.plainBackground).opacity(0.95),
                            in: .rect(cornerRadius: state.cornerRadius, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 12, y: 10)
                .padding(36)
        }
    }

    private static func wallpaper(_ hex: Int) -> Color {
        Color(.sRGB,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}

/// `HUDContentView` itself, hosted, as `PillPreview` hosts it.
struct HeroPill: NSViewRepresentable {
    let model: HUDContentView.Model

    func makeNSView(context: Context) -> HUDContentView {
        let view = HUDContentView(frame: .zero)
        view.retarget(model)
        view.settle()
        return view
    }

    func updateNSView(_ view: HUDContentView, context: Context) {}
}

@MainActor
func renderReadme() throws {
    let images = "docs/images"

    var snapshot = EngineSnapshot()
    snapshot.continuousWorkSeconds = 52 * 60 + 13
    snapshot.todayActiveSeconds = 4 * 3600 + 7 * 60
    guard let model = HUDModel(scale: 20).build(snapshot, presentation: .session, formatter: TimeFormatter()) else {
        fatalError("the hero's snapshot builds no pill")
    }
    try write(HeroView(model: model), size: NSSize(width: 600, height: 300),
              to: URL(fileURLWithPath: "\(images)/hero.png"))
    try render(tab: .history, size: WindowMetrics.defaultSize, name: "history", in: images)
}

@main
enum RenderWindowPreview {
    static func main() throws {
        try MainActor.assumeIsolated {
            // No bundle here, so the app's own registration never runs. Same
            // code path, repo paths instead of resource URLs.
            let resources = URL(fileURLWithPath: "Sources/Elapse/Resources", isDirectory: true)
            HUDFonts.register((try? FileManager.default.contentsOfDirectory(
                at: resources.appendingPathComponent("Fonts"),
                includingPropertiesForKeys: nil)) ?? [])
            HUDIcons.searchPaths = [resources.appendingPathComponent("Icons")]
            // The sidebar shows `NSApp.applicationIconImage`, which without a
            // bundle is a folder. The asset catalog's icon stands in.
            NSApplication.shared.applicationIconImage = NSImage(contentsOf: resources
                .appendingPathComponent("Assets.xcassets/AppIcon.appiconset/icon_512x512.png"))

            let argument = CommandLine.arguments.dropFirst().first
            // Before the tab parse, which falls back to Settings for anything it does not know.
            if argument == "readme" {
                try renderReadme()
                return
            }
            let tab = argument.flatMap(WindowTab.init(rawValue:)) ?? .settings
            try render(tab: tab, size: WindowMetrics.defaultSize, name: tab.rawValue)
            try render(tab: tab, size: NSSize(width: WindowMetrics.minimumSize.width, height: 900),
                       name: "\(tab.rawValue)-narrow")
            if tab == .settings {
                let full = NSSize(width: WindowMetrics.defaultSize.width, height: 1240)
                let states: [(String, UpdateStatus)] = [
                    ("idle", .idle(lastChecked: Date().addingTimeInterval(-12 * 60))),
                    ("checking", .checking),
                    ("ready", .ready(version: "0.5.0")),
                    ("failed", .failed),
                ]
                for (state, status) in states {
                    try render(tab: tab, size: full, name: "settings-full-\(state)", updateStatus: status)
                }
            }
        }
    }
}
