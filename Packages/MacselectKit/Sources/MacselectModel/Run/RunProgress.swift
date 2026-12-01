import Foundation

/// A progress snapshot. Producers throttle to about ten updates per second (CLAUDE.md 3a).
public struct RunProgress: Hashable, Sendable {
    public var runID: RunID
    public var collectionID: CollectionID
    public var phase: RunPhase
    public var completedBytes: Int64
    public var totalBytes: Int64
    public var completedFiles: Int
    public var totalFiles: Int
    /// Target path of the item being processed, if any.
    public var currentItem: String?
    /// Destination being written, during `transferring`.
    public var destinationID: DestinationID?
    public var estimatedRemaining: Duration?
    /// Set once with the final snapshot.
    public var outcome: RunOutcome?

    public init(
        runID: RunID,
        collectionID: CollectionID,
        phase: RunPhase,
        completedBytes: Int64 = 0,
        totalBytes: Int64 = 0,
        completedFiles: Int = 0,
        totalFiles: Int = 0,
        currentItem: String? = nil,
        destinationID: DestinationID? = nil,
        estimatedRemaining: Duration? = nil,
        outcome: RunOutcome? = nil
    ) {
        self.runID = runID
        self.collectionID = collectionID
        self.phase = phase
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
        self.completedFiles = completedFiles
        self.totalFiles = totalFiles
        self.currentItem = currentItem
        self.destinationID = destinationID
        self.estimatedRemaining = estimatedRemaining
        self.outcome = outcome
    }

    /// Fraction 0…1 based on bytes, falling back to files.
    public var fractionCompleted: Double {
        if totalBytes > 0 { return min(1, Double(completedBytes) / Double(totalBytes)) }
        if totalFiles > 0 { return min(1, Double(completedFiles) / Double(totalFiles)) }
        return 0
    }
}
