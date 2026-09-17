import Foundation

/// Keeps App Nap off our back while the user is working.
///
/// An `LSUIElement` app with no visible windows is a prime candidate for
/// napping, and napping throttles timers. That cannot corrupt the counters —
/// the credit maths is delta-based and immune to lateness — but it can delay
/// the HUD appearing, which is the entire product.
@MainActor
final class ActivityAssertion {

    private var token: (any NSObjectProtocol)?

    func setHeld(_ held: Bool) {
        if held {
            guard token == nil else { return }
            token = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated],
                reason: "Tracking continuous computer use")
        } else {
            guard let token else { return }
            ProcessInfo.processInfo.endActivity(token)
            self.token = nil
        }
    }
}
