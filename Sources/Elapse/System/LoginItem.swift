import Foundation
import ServiceManagement

/// Launch at login, via `SMAppService.mainApp` — no helper bundle, no
/// `SMLoginItem` plist.
///
/// Three things bite here, so all three are handled rather than discovered:
/// the API requires the app to be code signed; it registers whatever path the
/// app is currently running from; and the user can disable the item in System
/// Settings, which shows up as `.requiresApproval` rather than an error.
enum LoginItem {

    static var service: SMAppService { .mainApp }

    static var status: SMAppService.Status { service.status }

    static var isEnabled: Bool { status == .enabled }

    static var needsApproval: Bool { status == .requiresApproval }

    /// Registering from a DerivedData build would register *that* path, and the
    /// login item would break the moment the build directory is cleaned.
    static var isInstalledInApplications: Bool {
        Bundle.main.bundleURL.path.hasPrefix("/Applications/")
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            guard isInstalledInApplications else {
                throw LoginItemError.notInstalled
            }
            try service.register()
        } else if status != .notRegistered {
            try service.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    enum LoginItemError: LocalizedError {
        case notInstalled
        var errorDescription: String? {
            String(localized: "loginItem.error.notInstalled",
                   defaultValue: "Elapse musi leżeć w /Applications, żeby startować przy logowaniu. Uruchom make install.",
                   comment: "Shown in Settings when Launch at login is switched on from a build outside /Applications")
        }
    }
}
