import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// Plays a scripted sequence of progress values per run. For previews and UI tests.
public final class StubRunExecutor: RunExecuting, Sendable {
    private let phases: [RunPhase]
    private let outcome: RunOutcome
    private let stepDelay: Duration
    private let running = Mutex<[CollectionID: Task<Void, Never>]>([:])
    private let requests = Mutex<[RunRequest]>([])

    public init(
        phases: [RunPhase] = [.resolving, .creatingImage, .copying, .converting, .verifying, .transferring],
        outcome: RunOutcome = .succeeded, stepDelay: Duration = .zero
    ) {
        self.phases = phases
        self.outcome = outcome
        self.stepDelay = stepDelay
    }

    /// All requests received so far, without the password.
    public var receivedRequests: [RunRequest] { requests.withLock { $0 } }

    public func run(_ request: RunRequest) -> AsyncStream<RunProgress> {
        let collectionID = request.collection.id
        var stored = request
        stored.password = nil
        requests.withLock { $0.append(stored) }
        let (stream, continuation) = AsyncStream.makeStream(of: RunProgress.self)
        let runID = RunID()
        let task = Task { [phases, outcome, stepDelay] in
            for (index, phase) in phases.enumerated() {
                if Task.isCancelled { break }
                continuation.yield(
                    RunProgress(
                        runID: runID, collectionID: collectionID, phase: phase, completedBytes: Int64(index),
                        totalBytes: Int64(phases.count)))
                if stepDelay > .zero { try? await Task.sleep(for: stepDelay) }
            }
            let final: RunOutcome = Task.isCancelled ? .cancelled : outcome
            continuation.yield(
                RunProgress(
                    runID: runID, collectionID: collectionID, phase: .finished,
                    completedBytes: Int64(phases.count), totalBytes: Int64(phases.count), outcome: final))
            continuation.finish()
        }
        running.withLock { $0[collectionID] = task }
        continuation.onTermination = { [self] _ in
            _ = self.running.withLock { $0.removeValue(forKey: collectionID) }
        }
        return stream
    }

    public func cancel(_ collection: CollectionID) async {
        running.withLock { $0[collection] }?.cancel()
    }

    public func isRunning(_ collection: CollectionID) async -> Bool {
        running.withLock { $0[collection] != nil }
    }
}
