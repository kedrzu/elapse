import Foundation

/// Whether this process may run the updater at all.
///
/// Only the shipping configuration updates itself. A Debug build would be
/// replaced by the latest release behind the developer's back; a fast run is a
/// different app with its own data and has no business restarting into the real
/// one; and under tests the app is only a host for the test bundle, where an
/// update would relaunch it in the middle of a run.
enum UpdaterStartPolicy {

    static func shouldStart(isRunningTests: Bool, isDebugBuild: Bool, isAccelerated: Bool) -> Bool {
        !isRunningTests && !isDebugBuild && !isAccelerated
    }

    /// The configuration this binary was compiled in. Only the compiler knows,
    /// so it is asked here rather than threaded through as a setting.
    static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
