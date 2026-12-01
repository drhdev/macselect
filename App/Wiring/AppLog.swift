import os

/// The app target's loggers: subsystem `local.macselect`, one category per concern (CLAUDE.md §3).
/// Paths are logged with `privacy: .private`, secrets never.
nonisolated enum AppLog {
    static let subsystem = "local.macselect"

    /// Building the services, launch and termination.
    static let lifecycle = Logger(subsystem: subsystem, category: "App.Lifecycle")
    /// Posting and answering user notifications.
    static let notifications = Logger(subsystem: subsystem, category: "App.Notifications")
    /// Runs observed by the composition root (outcomes, shutdown).
    static let runs = Logger(subsystem: subsystem, category: "App.Runs")
}
