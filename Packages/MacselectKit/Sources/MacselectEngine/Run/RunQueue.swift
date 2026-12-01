import MacselectModel

/// The queue of one collection: at most one run at a time and one waiting behind it.
/// Further requests while one is waiting end at once with `alreadyRunning`, so triggers cannot pile up.
actor RunQueue {
    static let maximumWaiting = 1

    private var current: Task<Void, Never>?
    private var waiting: [RunJob] = []

    /// A run is active or waiting.
    var isBusy: Bool { current != nil }
    var waitingCount: Int { waiting.count }

    func submit(_ job: RunJob) {
        if current == nil {
            start(job)
        } else if waiting.count < Self.maximumWaiting {
            waiting.append(job)
        } else {
            job.finishWithoutRunning(.failed(.alreadyRunning(collectionName: job.request.collection.name)))
        }
    }

    /// Cancels the active run (its cleanup still runs) and drops waiting runs.
    func cancelAll() {
        let dropped = waiting
        waiting.removeAll()
        for job in dropped { job.finishWithoutRunning(.cancelled) }
        current?.cancel()
    }

    private func start(_ job: RunJob) {
        current = Task.detached(priority: job.priority) { [self] in
            await job.execute()
            await jobDidFinish()
        }
    }

    private func jobDidFinish() {
        current = nil
        if !waiting.isEmpty { start(waiting.removeFirst()) }
    }
}
