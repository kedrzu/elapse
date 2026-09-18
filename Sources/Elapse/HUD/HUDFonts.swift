import AppKit
import CoreText

/// The pill's two faces: JetBrains Mono for everything that counts, the system
/// font for the words that label it.
///
/// The counter face is bundled rather than borrowed. `monospacedDigitSystemFont`
/// — what this pill used before — keeps the digits tabular but leaves the
/// letters proportional, so `4h 07m` sits on a different rhythm than `1:04:37`
/// right next to it. In a readout built entirely out of columns of numbers that
/// difference is the whole game, and a real monospace is the only thing that
/// settles it.
///
/// Resolving a face is nonisolated — it is a lookup, and the metrics structs
/// that need it are plain values with no actor of their own. Only registration,
/// which mutates state, is pinned to the main actor.
enum HUDFonts {

    /// Registered faces, so a second call is free rather than an error the
    /// font manager logs.
    @MainActor private static var registered: Set<URL> = []

    /// Hands the bundled `.ttf` files to the process font manager.
    ///
    /// Explicit registration rather than `ATSApplicationFontsPath` in the
    /// Info.plist: `make hud-preview` compiles these sources into a plain
    /// command-line tool with no bundle at all, and one code path that both the
    /// app and the preview can call is the only way that preview stays honest.
    @MainActor static func register(_ urls: [URL]) {
        for url in urls where url.pathExtension.lowercased() == "ttf" {
            guard registered.insert(url).inserted else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Registers whatever faces the bundle carries. Both layouts are checked
    /// because whether Xcode flattens `Resources/Fonts` into `Resources` is a
    /// build-phase detail, not something worth depending on.
    @MainActor static func registerBundled(in bundle: Bundle = .main) {
        register((bundle.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (bundle.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []))
    }

    /// The counter face.
    ///
    /// Falls back to SF Mono when the bundled files are missing: a resource
    /// that failed to copy should cost a typeface, not the HUD.
    static func value(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let face = weight >= .medium ? "JetBrainsMono-Medium" : "JetBrainsMono-Regular"
        return NSFont(name: face, size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: weight)
    }

    /// The label face. The system font, because these are words — `PRACA`,
    /// `DZIŚ` — and the system font is what words on this platform look like.
    static func label(size: CGFloat) -> NSFont {
        .systemFont(ofSize: size, weight: .semibold)
    }
}
