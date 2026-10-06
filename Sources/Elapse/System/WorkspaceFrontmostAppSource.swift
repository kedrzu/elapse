import AppKit

/// The application in front, as the workspace reports it.
///
/// Read on every tick rather than cached from the activation notification:
/// `SystemEventObserver` uses that notification only to ask for a tick now.
struct WorkspaceFrontmostAppSource: FrontmostAppSource {
    var frontmostBundleID: String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}
