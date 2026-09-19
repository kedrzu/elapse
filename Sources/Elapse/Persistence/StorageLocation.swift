import Foundation

/// Where this run keeps everything it remembers.
///
/// There is exactly one reason this type exists, and it is worth writing down
/// in full because the failure it prevents is silent and unrecoverable.
///
/// `ELAPSE_FAST=1` divides every threshold by sixty so a whole day's behaviour
/// can be walked through in a minute. That makes it a *different app*: it ends
/// a session after five seconds of silence, counts breaks that never happened,
/// and — because persistence is the whole point of `StateStore` — writes all of
/// it down. Pointed at the real store, which is what it used to do, one
/// debugging run reaches into the user's actual day and destroys it. That is
/// not hypothetical: on 2026-09-19 a fast-mode run closed a live 68-minute
/// session nine seconds after it launched, and there is no undo, because
/// surviving restarts is exactly the job this data has.
///
/// So the rule is one line with no exceptions: **an accelerated run shares
/// nothing with a real one.** Its counters, its event log and its preferences
/// all live somewhere else. The cost is that fast mode starts from factory
/// settings rather than from yours — which is the right default anyway when
/// the point is to reproduce something.
enum StorageLocation {

    /// Read from the environment every time rather than cached: this is called
    /// a handful of times at launch, and a cached copy is a thing that can be
    /// wrong.
    static var isAccelerated: Bool {
        ProcessInfo.processInfo.environment["ELAPSE_FAST"] == "1"
    }

    /// `~/Library/Application Support/Elapse`, or `…/Elapse (fast)` when
    /// accelerated. A sibling directory rather than a temporary one, so a fast
    /// run's own state still survives its own restart — which is half of what
    /// there is to test in fast mode.
    static var supportDirectory: URL { supportDirectory(accelerated: isAccelerated) }

    /// The preferences domain. A separate suite under acceleration, so a fast
    /// run cannot repark the real HUD, resize its type, or answer the
    /// first-launch question on the user's behalf.
    static var defaults: UserDefaults { defaults(accelerated: isAccelerated) }

    // The branch taken explicitly, so both halves can be tested from one
    // process. The test bundle inherits the run scheme's `ELAPSE_FAST`, so a
    // test that could only observe the branch it happens to be running in
    // would be unable to say anything about the one that ships.

    static func supportDirectory(accelerated: Bool) -> URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(accelerated ? "Elapse (fast)" : "Elapse", isDirectory: true)
    }

    static func defaults(accelerated: Bool) -> UserDefaults {
        guard accelerated else { return .standard }
        return UserDefaults(suiteName: "dev.kedrzu.Elapse.fast") ?? .standard
    }

    /// Printed once at launch. A run that quietly writes somewhere else is
    /// worse than one that says so.
    static func announce() {
        guard isAccelerated else { return }
        NSLog("Elapse: ELAPSE_FAST — thresholds ÷60, state in %@, preferences in the .fast suite",
              supportDirectory.path)
    }
}
