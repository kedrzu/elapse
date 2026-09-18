import AppKit
import Foundation

/// Routes SIGTERM and SIGINT through the ordinary quit path.
///
/// Without this they are fatal on delivery: AppKit installs no handler of its
/// own, so the default disposition kills the process before
/// `applicationWillTerminate` gets to flush anything. That matters more here
/// than it looks. `make run` and `make install` both `pkill` the running copy,
/// so every rebuild discarded up to a minute of counters — and, worse, left no
/// record that the app had been *asked* to stop, which is the one piece of
/// evidence that lets the next launch tell a rebuild from an absence.
@MainActor
enum TerminationSignals {

    /// Held for the life of the process. A signal source that goes out of scope
    /// is cancelled, and a cancelled source delivers nothing.
    private static var sources: [any DispatchSourceSignal] = []

    static func install() {
        for number in [SIGTERM, SIGINT] {
            // Required, and easy to miss: a dispatch source *observes* a signal,
            // it does not consume it. Left at its default disposition the signal
            // still terminates the process outright and the handler never runs.
            signal(number, SIG_IGN)

            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            source.resume()
            sources.append(source)
        }
    }
}
