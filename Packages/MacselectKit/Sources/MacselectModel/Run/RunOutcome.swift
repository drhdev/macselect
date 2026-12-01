/// How a run ended.
public enum RunOutcome: Hashable, Sendable, Codable {
    case succeeded
    /// Image written, but some entries were missing or stale.
    case succeededWithWarnings
    case failed(MacselectError)
    /// Cancelled by the user; nothing half-finished remains.
    case cancelled
}

/// Result per destination of a run.
public enum DestinationOutcome: Hashable, Sendable, Codable {
    case written(fileName: String, bytes: Int64)
    case skipped
    case failed(MacselectError)
}
