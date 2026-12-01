import MacselectModel

/// What a run collected on its way, turned into the `RunRecord` at the end.
struct RunTally: Sendable {
    /// Issues from resolving plus entries skipped while copying.
    var issues: [NodeIssue] = []
    /// Entries that were resolved as included but could not be copied.
    var skippedEntries = 0
    var destinations: [RunRecord.DestinationResult] = []
    var fileCount = 0
    var totalBytes: Int64 = 0
    var password = PasswordStamp(ref: .default, version: 0)

    mutating func record(_ destination: DestinationID, _ outcome: DestinationOutcome) {
        destinations.append(RunRecord.DestinationResult(destinationID: destination, outcome: outcome))
    }

    mutating func addSkipped(_ newIssues: [NodeIssue]) {
        skippedEntries += newIssues.count
        issues.append(contentsOf: newIssues)
    }

    var hasWrittenDestination: Bool {
        destinations.contains {
            if case .written = $0.outcome { return true }
            return false
        }
    }

    var firstDestinationError: MacselectError? {
        for result in destinations {
            if case .failed(let error) = result.outcome { return error }
        }
        return nil
    }

    /// The outcome of a run that reached its end.
    var successOutcome: RunOutcome {
        let destinationProblem = destinations.contains {
            if case .written = $0.outcome { return false }
            return true
        }
        let hasWarnings = skippedEntries > 0 || destinationProblem || issues.contains { $0.status.isWarning }
        return hasWarnings ? .succeededWithWarnings : .succeeded
    }
}
