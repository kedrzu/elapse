import Foundation
import Testing
@testable import Elapse

/// One rule, and the reason it exists is a day of the user's history that a
/// debugging run destroyed: an accelerated run shares no storage with a real
/// one. These hold the three places that could leak.
///
/// The test bundle inherits the run scheme's `ELAPSE_FAST=1`, which is why
/// `StorageLocation` exposes the branch explicitly — a suite that could only
/// see the mode it happens to be running in would have nothing to say about
/// the one that ships.
@Suite("Storage location")
struct StorageLocationTests {

    @Test("A fast run writes to a different directory than a real one")
    func acceleratedStorageIsSeparate() {
        let real = StorageLocation.supportDirectory(accelerated: false)
        let fast = StorageLocation.supportDirectory(accelerated: true)

        #expect(real != fast)
        #expect(real.lastPathComponent == "Elapse")
        #expect(fast.lastPathComponent == "Elapse (fast)")
        // Siblings, so a fast run's own state survives its own restart —
        // half of what there is to exercise in fast mode.
        #expect(real.deletingLastPathComponent() == fast.deletingLastPathComponent())
    }

    @Test("A fast run writes to a different preferences domain")
    func acceleratedPreferencesAreSeparate() {
        #expect(StorageLocation.defaults(accelerated: false) == UserDefaults.standard)
        #expect(StorageLocation.defaults(accelerated: true) != UserDefaults.standard)
    }

    /// The switch must be opt-in. A default of `true` would mean the shipping
    /// app writes to the sandbox and appears to lose everything on launch.
    @Test("Acceleration is opt-in, and drives both the thresholds and the store")
    @MainActor
    func accelerationIsOptIn() {
        let accelerated = ProcessInfo.processInfo.environment["ELAPSE_FAST"] == "1"
        #expect(StorageLocation.isAccelerated == accelerated)
        #expect(Settings.accelerationFactor == (accelerated ? 60 : 1))
        #expect(StorageLocation.supportDirectory
                == StorageLocation.supportDirectory(accelerated: accelerated))
    }

    /// Both stores ask the one authority rather than each rebuilding the path,
    /// which is how one of them ends up not getting the fix.
    @Test("Both stores default to the one location")
    @MainActor
    func bothStoresAskTheOneAuthority() {
        #expect(StateStore().fileURL.deletingLastPathComponent()
                == StorageLocation.supportDirectory)
        #expect(EventLog().directoryURL.deletingLastPathComponent()
                == StorageLocation.supportDirectory)
    }
}
