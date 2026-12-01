import MacselectModel
import Observation

/// Run state of one collection. Kept per collection so a progress update only redraws that row.
@Observable
public final class RunState {
    public let collectionID: CollectionID
    /// Latest progress of the current run, `nil` while idle.
    public var progress: RunProgress?
    /// Most recent finished run, for the status in sidebar and menu bar.
    public var lastRecord: RunRecord?

    public init(collectionID: CollectionID) {
        self.collectionID = collectionID
    }

    public var isRunning: Bool { progress != nil && progress?.outcome == nil }
}
