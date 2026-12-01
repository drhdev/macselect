import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// Wraps the run executor for the whole app, so runs started by the window, the menu bar and the trigger
/// coordinator are treated alike:
///
/// - Runs wait until the launch cleanup of orphaned temporary images is done (E24); afterwards they start
///   synchronously, keeping the executor's submission order.
/// - The outcome of every run becomes a notification (E24, E25), filtered by the user's settings.
/// - Active runs are tracked, so termination can cancel them and wait for their cleanup.
/// - Progress of automatic runs (schedule, volume, share, login) is handed to an observer, so the window and
///   the menu bar show them like runs the user started.
nonisolated final class ObservedRunExecutor: RunExecuting {
    typealias NoticePoster = @Sendable (RunNotice) async -> Void
    typealias ProgressObserver = @Sendable (RunProgress) async -> Void

    private struct State {
        var isReady = false
        var isShuttingDown = false
        var waitingForReady: [CheckedContinuation<Void, Never>] = []
        var active: [UUID: (collection: CollectionID, relay: Task<Void, Never>)] = [:]
    }

    private let base: any RunExecuting
    private let settings: any SettingsStoring
    private let postNotice: NoticePoster
    private let state = Mutex(State())
    private let automaticProgressObserver = Mutex<ProgressObserver?>(nil)

    /// - Parameters:
    ///   - base: the real executor.
    ///   - settings: read after each run for the notification preferences.
    ///   - postNotice: shows a notification.
    init(base: any RunExecuting, settings: any SettingsStoring, postNotice: @escaping NoticePoster) {
        self.base = base
        self.settings = settings
        self.postNotice = postNotice
    }

    /// Receives every snapshot of runs not started by the user, including the final one.
    func observeAutomaticRuns(_ observer: @escaping ProgressObserver) {
        automaticProgressObserver.withLock { $0 = observer }
    }

    // MARK: Launch and shutdown

    /// Lets runs start; called once the launch cleanup finished.
    func markReady() {
        let waiting = state.withLock { state in
            state.isReady = true
            defer { state.waitingForReady.removeAll() }
            return state.waitingForReady
        }
        for continuation in waiting { continuation.resume() }
    }

    /// Cancels all runs and waits until their cleanup is done, at most `timeout`. New runs end as cancelled.
    func cancelAllAndWait(timeout: Duration) async {
        let (active, waiting) = state.withLock { state in
            state.isShuttingDown = true
            state.isReady = true
            defer { state.waitingForReady.removeAll() }
            return (Array(state.active.values), state.waitingForReady)
        }
        for continuation in waiting { continuation.resume() }
        guard !active.isEmpty else { return }
        AppLog.runs.info("Cancelling \(active.count, privacy: .public) runs before quitting")
        for collection in Set(active.map(\.collection)) {
            await base.cancel(collection)
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for entry in active { await entry.relay.value }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
            }
            await group.next()
            group.cancelAll()
        }
    }

    // MARK: RunExecuting

    func run(_ request: RunRequest) -> AsyncStream<RunProgress> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: RunProgress.self, bufferingPolicy: .bufferingNewest(128))
        let id = UUID()
        let priority: TaskPriority = request.isUserInitiated ? .userInitiated : .utility
        state.withLock { state in
            // Started now when ready, so the executor sees requests in the order they were made.
            let started = state.isReady && !state.isShuttingDown ? base.run(request) : nil
            let relay = Task(priority: priority) {
                await self.relay(request, started: started, to: continuation)
                self.state.withLock { _ = $0.active.removeValue(forKey: id) }
            }
            state.active[id] = (request.collection.id, relay)
        }
        return stream
    }

    func cancel(_ collection: CollectionID) async {
        await base.cancel(collection)
    }

    func isRunning(_ collection: CollectionID) async -> Bool {
        await base.isRunning(collection)
    }

    // MARK: Private

    private func relay(
        _ request: RunRequest, started: AsyncStream<RunProgress>?,
        to continuation: AsyncStream<RunProgress>.Continuation
    ) async {
        defer { continuation.finish() }
        let progress: AsyncStream<RunProgress>
        if let started {
            progress = started
        } else {
            await waitUntilReady()
            if state.withLock({ $0.isShuttingDown }) {
                continuation.yield(
                    RunProgress(
                        runID: RunID(), collectionID: request.collection.id, phase: .finished, outcome: .cancelled))
                return
            }
            progress = base.run(request)
        }
        let observer = request.isUserInitiated ? nil : automaticProgressObserver.withLock { $0 }
        var outcome: RunOutcome?
        for await snapshot in progress {
            if let final = snapshot.outcome { outcome = final }
            continuation.yield(snapshot)
            await observer?(snapshot)
        }
        guard let outcome else { return }
        await report(outcome, of: request)
    }

    private func waitUntilReady() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumeNow = state.withLock { state in
                if state.isReady { return true }
                state.waitingForReady.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    private func report(_ outcome: RunOutcome, of request: RunRequest) async {
        let preferences: AppSettings.Notifications
        do {
            preferences = try await settings.load().notifications
        } catch {
            preferences = AppSettings.Notifications()
        }
        guard let notice = RunNotice.make(for: request, outcome: outcome, preferences: preferences) else { return }
        await postNotice(notice)
    }
}
