import MacselectModel
import MacselectPorts

/// One requested run with the stream its caller listens to.
struct RunJob: Sendable {
    let request: RunRequest
    let runID: RunID
    let continuation: AsyncStream<RunProgress>.Continuation
    let dependencies: RunDependencies

    /// UI-started runs at `userInitiated`, scheduled runs at `utility` (CLAUDE.md 3a).
    var priority: TaskPriority { request.isUserInitiated ? .userInitiated : .utility }

    /// Runs the pipeline, holding a system activity for its duration, and ends the stream.
    func execute() async {
        let activity = await dependencies.activity.beginActivity(
            reason: "macselect backup", userInitiated: request.isUserInitiated)
        let reporter = ProgressReporter(
            runID: runID, collectionID: request.collection.id, continuation: continuation)
        let cleanup = RunCleanup(images: dependencies.images, fileWriter: dependencies.fileWriter)
        let pipeline = RunPipeline(
            request: request, runID: runID, startedAt: dependencies.clock.now, dependencies: dependencies,
            reporter: reporter, cleanup: cleanup)
        let record = await pipeline.execute()
        await activity.end()
        reporter.finish(record.outcome)
    }

    /// Ends the stream of a run that never started (cancelled while waiting, or rejected).
    func finishWithoutRunning(_ outcome: RunOutcome) {
        continuation.yield(
            RunProgress(runID: runID, collectionID: request.collection.id, phase: .finished, outcome: outcome))
        continuation.finish()
    }
}
