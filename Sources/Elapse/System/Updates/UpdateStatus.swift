import Foundation

/// What the updater is doing, for Settings and the menu.
///
/// Plain Foundation on purpose: the preview tools compile the Settings view
/// with bare `swiftc`, and nothing they build may reach Sparkle.
enum UpdateStatus: Sendable, Equatable {
    /// Nothing in flight. `lastChecked` is `nil` until a check has finished in
    /// this run — and stays `nil` for good when the updater never starts.
    case idle(lastChecked: Date?)
    case checking
    /// Downloaded, verified and waiting for a break to install in.
    case ready(version: String)
    /// The last check went wrong — no network, a bad feed, a bad signature.
    case failed
}
