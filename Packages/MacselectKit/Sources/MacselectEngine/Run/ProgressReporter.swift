import MacselectModel
import Synchronization

/// Publishes the progress snapshots of one run.
///
/// Phase changes are sent at once; byte and file updates at most every `minimumInterval`, so the UI receives
/// about ten updates per second no matter how fast files are copied (CLAUDE.md 3a: throttle in the core).
final class ProgressReporter: Sendable {
    static let minimumInterval: Duration = .milliseconds(100)
    /// The remaining time is estimated only after this much time in a phase, to avoid wild first guesses.
    static let estimateWarmUp: Duration = .seconds(1)

    private struct State {
        var snapshot: RunProgress
        var lastEmission: Duration?
        var phaseStart: Duration = .zero
        var isFinished = false
    }

    private let state: Mutex<State>
    private let continuation: AsyncStream<RunProgress>.Continuation
    private let elapsed: @Sendable () -> Duration

    /// - Parameters:
    ///   - runID: the run the snapshots belong to.
    ///   - collectionID: the collection of the run.
    ///   - continuation: the stream the caller listens to.
    ///   - elapsed: monotonic time since the run started; replaceable in tests.
    init(
        runID: RunID,
        collectionID: CollectionID,
        continuation: AsyncStream<RunProgress>.Continuation,
        elapsed: (@Sendable () -> Duration)? = nil
    ) {
        state = Mutex(State(snapshot: RunProgress(runID: runID, collectionID: collectionID, phase: .resolving)))
        self.continuation = continuation
        if let elapsed {
            self.elapsed = elapsed
        } else {
            let start = ContinuousClock.now
            self.elapsed = { ContinuousClock.now - start }
        }
    }

    /// The latest snapshot, for tests and the final record.
    var current: RunProgress { state.withLock { $0.snapshot } }

    /// Starts a phase and sends a snapshot immediately.
    func begin(_ phase: RunPhase, totalBytes: Int64 = 0, totalFiles: Int = 0, destination: DestinationID? = nil) {
        let now = elapsed()
        let snapshot = state.withLock { state -> RunProgress? in
            guard !state.isFinished else { return nil }
            state.snapshot.phase = phase
            state.snapshot.completedBytes = 0
            state.snapshot.totalBytes = totalBytes
            state.snapshot.completedFiles = 0
            state.snapshot.totalFiles = totalFiles
            state.snapshot.currentItem = nil
            state.snapshot.destinationID = destination
            state.snapshot.estimatedRemaining = nil
            state.phaseStart = now
            state.lastEmission = now
            return state.snapshot
        }
        if let snapshot { continuation.yield(snapshot) }
    }

    /// Updates counters within the current phase. Sends a snapshot only if the last one is old enough.
    func advance(completedBytes: Int64, completedFiles: Int? = nil, currentItem: String? = nil) {
        let now = elapsed()
        let snapshot = state.withLock { state -> RunProgress? in
            guard !state.isFinished else { return nil }
            state.snapshot.completedBytes = completedBytes
            if let completedFiles { state.snapshot.completedFiles = completedFiles }
            if let currentItem { state.snapshot.currentItem = currentItem }
            if let last = state.lastEmission, now - last < Self.minimumInterval { return nil }
            state.snapshot.estimatedRemaining = Self.estimate(
                completed: state.snapshot.completedBytes, total: state.snapshot.totalBytes,
                elapsed: now - state.phaseStart)
            state.lastEmission = now
            return state.snapshot
        }
        if let snapshot { continuation.yield(snapshot) }
    }

    /// Sends the final snapshot with the outcome and ends the stream. Later calls do nothing.
    func finish(_ outcome: RunOutcome) {
        let snapshot = state.withLock { state -> RunProgress? in
            guard !state.isFinished else { return nil }
            state.isFinished = true
            state.snapshot.phase = .finished
            state.snapshot.currentItem = nil
            state.snapshot.estimatedRemaining = nil
            state.snapshot.outcome = outcome
            return state.snapshot
        }
        guard let snapshot else { return }
        continuation.yield(snapshot)
        continuation.finish()
    }

    /// Linear estimate from the throughput of the current phase.
    static func estimate(completed: Int64, total: Int64, elapsed: Duration) -> Duration? {
        guard completed > 0, total > completed, elapsed >= estimateWarmUp else { return nil }
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let rate = Double(completed) / seconds
        guard rate > 0 else { return nil }
        return .seconds(Double(total - completed) / rate)
    }
}
