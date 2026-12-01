import MacselectModel

/// Exit codes of the `macselect` tool, following `sysexits(3)` where one fits. Documented in `macselect help`.
nonisolated enum CLIExitCode: Int32, Hashable, Sendable, CaseIterable {
    case success = 0
    /// The backup or the command failed.
    case failure = 1
    /// The backup finished, but some entries were missing or stale.
    case completedWithWarnings = 2
    /// `EX_USAGE`: the command line is wrong.
    case usage = 64
    /// `EX_NOINPUT`: no collection matches, or the name is ambiguous.
    case collectionNotFound = 66
    /// `EX_TEMPFAIL`: try again later (destination unreachable, run already active).
    case temporaryFailure = 75
    /// Interrupted with Ctrl-C (128 + SIGINT).
    case cancelled = 130

    /// The exit code for how a run ended.
    static func forOutcome(_ outcome: RunOutcome) -> CLIExitCode {
        switch outcome {
        case .succeeded: .success
        case .succeededWithWarnings: .completedWithWarnings
        case .failed(let error): forError(error)
        case .cancelled: .cancelled
        }
    }

    /// The exit code for a domain error.
    static func forError(_ error: MacselectError) -> CLIExitCode {
        switch error {
        case .alreadyRunning, .destinationUnreachable, .volumeNotFound, .networkMountFailed:
            .temporaryFailure
        case .cancelled:
            .cancelled
        default:
            .failure
        }
    }
}
