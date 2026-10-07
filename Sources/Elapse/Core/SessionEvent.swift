import Foundation

/// The things worth remembering after the fact.
///
/// The counters in `Counters` are an aggregate taken at an arbitrary instant:
/// every second between two writes is a second of drift, and a relaunch has to
/// guess what happened from the age of the file. Events are the opposite shape
/// — rare, timestamped, written the moment they happen — which is what lets a
/// session keep its identity across a restart of the app.
enum SessionEventKind: String, Codable, Sendable {
    case appStarted
    case appStopped
    case sessionStarted
    case sessionEnded
    case breakStarted
    case breakEnded
    case dayRolled
}

struct SessionEvent: Codable, Sendable, Equatable {
    /// When the event happened, on the wall clock — deliberately not when it was
    /// written. A session ends at the last real input before the silence, and
    /// the tick that notices can arrive long afterwards: a break that began and
    /// ended inside one late window is booked in a single pass.
    var at: Date
    var kind: SessionEventKind
    /// Length of the session for `.sessionEnded`, of the break for `.breakEnded`.
    var seconds: TimeInterval?
    /// Why, in the few cases where the kind alone does not say: `"break"` or
    /// `"manual"` for a session that ended, `"recovery"` for one closed by the
    /// relaunch path, `"clean"` for a deliberate quit, `"excludedApp"` for a
    /// break begun by an excluded app running — never which app it was.
    var reason: String?

    init(at: Date, kind: SessionEventKind,
         seconds: TimeInterval? = nil, reason: String? = nil) {
        self.at = at
        self.kind = kind
        self.seconds = seconds
        self.reason = reason
    }
}
