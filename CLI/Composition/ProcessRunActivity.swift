import Foundation
import MacselectPorts

/// Keeps the Mac awake while the tool runs a backup (CLAUDE.md 3a), via `ProcessInfo.beginActivity`.
/// The activity ends right after the run.
struct ProcessRunActivity: RunActivityAsserting {
    func beginActivity(reason: String, userInitiated: Bool) async -> any RunActivityToken {
        var options: ProcessInfo.ActivityOptions = [.idleSystemSleepDisabled, .suddenTerminationDisabled]
        options.insert(userInitiated ? .userInitiated : .background)
        return Token(activity: ActivityHandle(ProcessInfo.processInfo.beginActivity(options: options, reason: reason)))
    }

    /// The token returned by `beginActivity`; `ProcessInfo` accepts it from any thread.
    private struct ActivityHandle: @unchecked Sendable {
        // `NSObjectProtocol` is not `Sendable`, but `ProcessInfo.endActivity(_:)` is thread-safe and the
        // handle is only passed to it once.
        let value: any NSObjectProtocol

        init(_ value: any NSObjectProtocol) {
            self.value = value
        }
    }

    private struct Token: RunActivityToken {
        let activity: ActivityHandle

        func end() async {
            ProcessInfo.processInfo.endActivity(activity.value)
        }
    }
}
