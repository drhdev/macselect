import MacselectModel

/// Everything a run needs.
public struct RunRequest: Sendable {
    public var collection: BackupCollection
    public var trigger: RunTrigger
    /// Set when the user entered the password for this run ("ask every run").
    public var password: SecretData?

    public init(collection: BackupCollection, trigger: RunTrigger, password: SecretData? = nil) {
        self.collection = collection
        self.trigger = trigger
        self.password = password
    }

    /// Runs not started by the user run with low priority (CLAUDE.md 3a).
    public var isUserInitiated: Bool {
        switch trigger {
        case .manual, .menuBar, .commandLine, .shortcut: true
        case .schedule, .catchUp, .volumeMount, .shareReachable, .atLogin: false
        }
    }
}

/// Executes runs (concept §7.3), one queue per collection. Implemented by B1.
public protocol RunExecuting: Sendable {
    /// Starts or enqueues a run. The stream ends after the snapshot that carries the `outcome`.
    /// Cancellation and failures leave nothing behind.
    func run(_ request: RunRequest) -> AsyncStream<RunProgress>
    func cancel(_ collection: CollectionID) async
    func isRunning(_ collection: CollectionID) async -> Bool
}
