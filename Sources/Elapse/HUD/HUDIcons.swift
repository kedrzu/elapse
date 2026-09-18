import AppKit

/// The pill's iconography: Lucide, bundled as SVG.
///
/// Not SF Symbols. The design sheet is drawn in Lucide and the difference is
/// not incidental — Lucide is one 24pt grid, one 2pt stroke, round caps, no
/// filled variants. SF Symbols are optically sized against Apple's own weights
/// and mix outlined and filled shapes freely, so the nearest three names
/// (`hourglass`, `pause`, `shoeprints.fill`) came out as three different kinds
/// of drawing sitting in the same tile. One family and one weight is the rule
/// this pill was redrawn to obey, and borrowing the system's set quietly broke
/// it on the first glyph.
///
/// `NSImage` reads SVG natively, so these stay vector all the way to the
/// rasteriser and the size slider costs nothing.
@MainActor
enum HUDIcons {

    /// Extra places to look, for callers with no bundle — `make hud-preview`
    /// compiles these sources into a plain command-line tool.
    static var searchPaths: [URL] = []

    private static var cache: [String: NSImage] = [:]

    /// Names are Lucide's own, so a glyph swap in `design.pen` is the same word
    /// here.
    static func vector(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        guard let url = url(for: name), let image = NSImage(contentsOf: url) else { return nil }
        cache[name] = image
        return image
    }

    private static func url(for name: String) -> URL? {
        if let bundled = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "Icons")
            ?? Bundle.main.url(forResource: name, withExtension: "svg") {
            return bundled
        }
        return searchPaths
            .map { $0.appendingPathComponent("\(name).svg") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
