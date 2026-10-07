import AppKit

/// The applications running, as the workspace reports them.
///
/// Read on every tick rather than cached from the launch and terminate
/// notifications: `SystemEventObserver` uses those only to ask for a tick now.
struct WorkspaceRunningAppsSource: RunningAppsSource {
    var runningBundleIDs: Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
}
