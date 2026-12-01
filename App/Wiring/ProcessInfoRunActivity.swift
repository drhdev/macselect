import Foundation
import MacselectPorts
import Synchronization

/// Holds a `ProcessInfo` activity while a run is active (CLAUDE.md 3a, E24/E27): idle sleep and sudden
/// termination are prevented only for the duration of the run; App Nap stays allowed while idle.
nonisolated struct ProcessInfoRunActivity: RunActivityAsserting {
    /// Options for runs the user started: user-initiated priority, no idle sleep.
    static let userInitiatedOptions: ProcessInfo.ActivityOptions = [.userInitiated, .idleSystemSleepDisabled]
    /// Options for scheduled and triggered runs: no idle sleep, but no raised priority.
    static let automaticOptions: ProcessInfo.ActivityOptions = [
        .idleSystemSleepDisabled, .suddenTerminationDisabled, .automaticTerminationDisabled,
    ]

    func beginActivity(reason: String, userInitiated: Bool) async -> any RunActivityToken {
        let options = userInitiated ? Self.userInitiatedOptions : Self.automaticOptions
        let activity = ProcessInfo.processInfo.beginActivity(options: options, reason: reason)
        return Token(activity: activity)
    }

    /// Ends the activity exactly once, even if `end()` is called again.
    private final class Token: RunActivityToken {
        private let activity: Mutex<(any NSObjectProtocol)?>

        init(activity: sending any NSObjectProtocol) {
            self.activity = Mutex(activity)
        }

        func end() async {
            // Ended inside the lock, so the non-Sendable token never leaves the mutex.
            activity.withLock { activity in
                if let token = activity.take() { ProcessInfo.processInfo.endActivity(token) }
            }
        }
    }
}
