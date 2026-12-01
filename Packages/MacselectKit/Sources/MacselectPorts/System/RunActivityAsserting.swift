/// Keeps the system from sleeping while a run is active (CLAUDE.md 3a, `ProcessInfo.beginActivity`).
///
/// The composition root wraps `ProcessInfo` in an implementation (C1); the engine never calls it directly.
public protocol RunActivityAsserting: Sendable {
    /// Begins an activity for one run.
    /// - Parameters:
    ///   - reason: why the activity is held, for diagnostics; never contains secrets.
    ///   - userInitiated: `true` when the user started the run, which allows a higher priority.
    /// - Returns: a token that ends the activity.
    func beginActivity(reason: String, userInitiated: Bool) async -> any RunActivityToken
}

/// Ends an activity started by `RunActivityAsserting`.
public protocol RunActivityToken: Sendable {
    /// Ends the activity. Called exactly once when the run is over.
    func end() async
}

/// Holds no activity. Default for tests and for builds without an implementation.
public struct NoRunActivity: RunActivityAsserting {
    public init() {}

    public func beginActivity(reason: String, userInitiated: Bool) async -> any RunActivityToken {
        Token()
    }

    private struct Token: RunActivityToken {
        func end() async {}
    }
}
