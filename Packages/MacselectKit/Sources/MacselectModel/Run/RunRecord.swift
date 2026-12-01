import Foundation

/// One history entry per run (concept §4.7). Stored as JSON Lines per collection.
public struct RunRecord: Hashable, Sendable, Codable, Identifiable {
    public struct DestinationResult: Hashable, Sendable, Codable {
        public var destinationID: DestinationID
        public var outcome: DestinationOutcome

        public init(destinationID: DestinationID, outcome: DestinationOutcome) {
            self.destinationID = destinationID
            self.outcome = outcome
        }
    }

    public var id: RunID
    public var collectionID: CollectionID
    public var trigger: RunTrigger
    public var startedAt: Date
    public var finishedAt: Date
    public var outcome: RunOutcome
    public var fileCount: Int
    public var totalBytes: Int64
    public var destinations: [DestinationResult]
    public var issues: [NodeIssue]
    /// Which password (version) protects the images of this run; never the password itself.
    public var password: PasswordStamp

    public init(
        id: RunID,
        collectionID: CollectionID,
        trigger: RunTrigger,
        startedAt: Date,
        finishedAt: Date,
        outcome: RunOutcome,
        fileCount: Int,
        totalBytes: Int64,
        destinations: [DestinationResult],
        issues: [NodeIssue],
        password: PasswordStamp
    ) {
        self.id = id
        self.collectionID = collectionID
        self.trigger = trigger
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.outcome = outcome
        self.fileCount = fileCount
        self.totalBytes = totalBytes
        self.destinations = destinations
        self.issues = issues
        self.password = password
    }

    public var duration: Duration { .seconds(finishedAt.timeIntervalSince(startedAt)) }
}
