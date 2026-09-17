import CoreGraphics
import Foundation

/// Lock and console state, polled from the window server's session dictionary.
///
/// Polled rather than driven by the `com.apple.screenIsLocked` distributed
/// notifications: those are undocumented and their delivery has changed across
/// releases. They are used elsewhere only as a hint to tick sooner.
///
/// Verified behaviour: `CGSSessionScreenIsLocked` is absent from the dictionary
/// entirely when the screen is unlocked, rather than present and false.
struct CGSessionStateSource: SessionStateSource {

    private var dictionary: [String: Any]? {
        CGSessionCopyCurrentDictionary() as? [String: Any]
    }

    var isScreenLocked: Bool {
        dictionary?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    var isOnConsole: Bool {
        dictionary?["kCGSSessionOnConsoleKey"] as? Bool ?? true
    }
}
