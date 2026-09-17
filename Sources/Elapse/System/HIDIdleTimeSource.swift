import CoreGraphics
import Foundation

/// Seconds since the last hardware input, read straight from the window server.
///
/// This needs no entitlement and triggers no TCC prompt, which is the whole
/// reason Elapse reads idle time instead of installing an event tap — a tap
/// would require Input Monitoring approval and would break on every rebuild.
///
/// Measured against `IOHIDSystem`'s `HIDIdleTime` over 24 seconds: the two agree
/// to within the cost of spawning `ioreg`. Same counter, less ceremony.
struct HIDIdleTimeSource: IdleTimeSource {

    /// `kCGAnyInputEventType` is `(CGEventType)(~0)`. It must be built from
    /// `UInt32`: a bare `~0` infers to `Int`, yields -1, and the failable
    /// initialiser returns nil.
    private static let anyInput = CGEventType(rawValue: ~UInt32(0))!

    func idleSeconds() -> TimeInterval {
        // `.hidSystemState`, not `.combinedSessionState`: the latter counts
        // events posted programmatically via CGEventPost, so mouse jigglers and
        // keyboard macros would masquerade as a human being present.
        max(0, CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: Self.anyInput))
    }
}
