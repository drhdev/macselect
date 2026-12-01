import Foundation
import MacselectModel
import MacselectPorts
import os

/// Watches the triggers of all collections and hands due runs to `RunExecuting` (concept §4.6, §7.6).
///
/// - **Schedule**: one timer for the earliest due date of all schedules. Missed occurrences are caught up
///   once at start, after wake, on session activation and after clock changes, if the schedule allows it.
/// - **Volume**: a run starts when a volume with the trigger's UUID is mounted.
/// - **Share reachable**: when a host of a network share destination becomes reachable and the last
///   successful run is older than the trigger's days. While the host stays reachable, the deadline is part of
///   the same single timer.
/// - **At login**: at `start(with:)` (the app launches as login item) and when the user session becomes
///   active again.
///
/// Resource rules (CLAUDE.md 3a): at most one pending wait; volume, reachability and system event streams are
/// consumed only while a matching trigger exists; bursts are debounced per collection (no new run while one is
/// running and none within `Timing.cooldown` of the previous triggered start). `stop()` ends all observation
/// but does not cancel runs already handed to the executor.
public actor TriggerCoordinator: TriggerCoordinating {
    /// Timing parameters of the coordinator.
    public struct Timing: Sendable {
        /// Minimum time between two triggered starts of the same collection.
        public var cooldown: Duration
        /// Minimum time before a share trigger tries again after an attempt that did not lead to a success.
        public var shareRetryInterval: Duration
        /// Minimum delay after which a late timer counts as a missed occurrence (at least 10 % of the wait).
        public var lateness: Duration

        public init(
            cooldown: Duration = .seconds(60), shareRetryInterval: Duration = .seconds(3600),
            lateness: Duration = .seconds(60)
        ) {
            self.cooldown = cooldown
            self.shareRetryInterval = shareRetryInterval
            self.lateness = lateness
        }
    }

    // MARK: Dependencies

    let clock: any WallClock
    let calculator: any ScheduleCalculating
    let runner: any RunExecuting
    let history: any HistoryStoring
    let volumes: any VolumeObserving
    let reachability: any ReachabilityObserving
    let systemEvents: any SystemEventObserving
    let timing: Timing
    let logger = Logger(subsystem: "local.macselect", category: "Engine")

    // MARK: State

    var isStarted = false
    var collections: [CollectionID: BackupCollection] = [:]
    var plan = TriggerPlan(collections: [])
    /// When the coordinator first saw a schedule of the collection; catch-up reference without any history.
    var scheduleKnownSince: [CollectionID: Date] = [:]
    /// The latest schedule occurrence already handed off, by timer or catch-up.
    var handledOccurrence: [CollectionID: Date] = [:]
    /// Start time of the last run this coordinator handed off, for debouncing.
    var lastTriggeredStart: [CollectionID: Date] = [:]
    /// Start of the last successful run, for share triggers; only meaningful for ids in `loadedHistory`.
    var lastSuccess: [CollectionID: Date] = [:]
    var loadedHistory: Set<CollectionID> = []
    /// Last time a share trigger was due and tried to start a run.
    var lastShareAttempt: [CollectionID: Date] = [:]
    var reachableHosts: Set<String> = []
    /// Tasks that drain the progress streams of runs this coordinator started.
    var runTasks: [CollectionID: Task<Void, Never>] = [:]

    // MARK: Observation

    var volumeTask: Task<Void, Never>?
    var systemEventTask: Task<Void, Never>?
    var hostTasks: [String: Task<Void, Never>] = [:]

    // MARK: Timer

    var timerTask: Task<Void, Never>?
    var timerDue: Date?
    var timerArmedAt: Date?
    var timerGeneration = 0
    var pendingItems: [DueItem] = []

    /// Creates a coordinator; nothing is observed before `start(with:)`.
    public init(
        clock: any WallClock,
        runner: any RunExecuting,
        history: any HistoryStoring,
        volumes: any VolumeObserving,
        reachability: any ReachabilityObserving,
        systemEvents: any SystemEventObserving,
        calculator: any ScheduleCalculating = ScheduleCalculator(),
        timing: Timing = Timing()
    ) {
        self.clock = clock
        self.runner = runner
        self.history = history
        self.volumes = volumes
        self.reachability = reachability
        self.systemEvents = systemEvents
        self.calculator = calculator
        self.timing = timing
    }

    deinit {
        timerTask?.cancel()
        volumeTask?.cancel()
        systemEventTask?.cancel()
        for task in hostTasks.values { task.cancel() }
    }

    // MARK: TriggerCoordinating

    /// Starts observing the triggers of `collections`, catches up missed schedules and runs login triggers.
    /// Calling it again while started behaves like `collectionsDidChange(_:)`.
    public func start(with collections: [BackupCollection]) async {
        guard !isStarted else {
            apply(collections)
            return
        }
        isStarted = true
        apply(collections)
        logger.info("Trigger coordinator started with \(collections.count, privacy: .public) collections")
        await checkMissedSchedules()
        await runLoginTriggers()
    }

    /// Replaces the watched collections; observations and the timer follow the new triggers. Does not catch up.
    public func collectionsDidChange(_ collections: [BackupCollection]) async {
        guard isStarted else { return }
        apply(collections)
    }

    /// Ends all observation and the timer. Runs already handed to the executor continue.
    public func stop() async {
        guard isStarted else { return }
        isStarted = false
        apply([])
        cancelTimer()
        scheduleKnownSince = [:]
        handledOccurrence = [:]
        lastTriggeredStart = [:]
        lastSuccess = [:]
        loadedHistory = []
        lastShareAttempt = [:]
        logger.info("Trigger coordinator stopped")
    }

    // MARK: Internal

    /// Due date of the single pending timer, if any.
    var nextDueDate: Date? { timerDue }

    /// Takes over a new set of collections and reconciles observations and the timer.
    func apply(_ list: [BackupCollection]) {
        let now = clock.now
        collections = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        plan = TriggerPlan(collections: list)
        for id in plan.schedules.keys where scheduleKnownSince[id] == nil {
            scheduleKnownSince[id] = now
        }
        let scheduled = Set(plan.schedules.keys)
        scheduleKnownSince = scheduleKnownSince.filter { scheduled.contains($0.key) }
        handledOccurrence = handledOccurrence.filter { scheduled.contains($0.key) }
        let shared = Set(plan.shareMaxAgeDays.keys)
        lastShareAttempt = lastShareAttempt.filter { shared.contains($0.key) }
        lastSuccess = lastSuccess.filter { shared.contains($0.key) }
        loadedHistory = loadedHistory.intersection(shared)
        lastTriggeredStart = lastTriggeredStart.filter { collections[$0.key] != nil }
        reconcileObservations()
        armTimer()
    }

    /// Hands a run to the executor unless it is debounced. Returns whether a run was started.
    @discardableResult
    func startRun(_ id: CollectionID, trigger: RunTrigger) async -> Bool {
        guard isStarted, collections[id] != nil else { return false }
        let now = clock.now
        if let last = lastTriggeredStart[id], now.timeIntervalSince(last) < timing.cooldown.timeInterval {
            logger.debug("Trigger \(trigger.rawValue, privacy: .public) debounced for \(id, privacy: .public)")
            return false
        }
        lastTriggeredStart[id] = now
        guard !(await runner.isRunning(id)) else {
            logger.debug("Trigger \(trigger.rawValue, privacy: .public) skipped, \(id, privacy: .public) is running")
            return false
        }
        guard isStarted, let collection = collections[id] else { return false }
        logger.info("Starting run of \(id, privacy: .public) by trigger \(trigger.rawValue, privacy: .public)")
        let stream = runner.run(RunRequest(collection: collection, trigger: trigger))
        runTasks[id] = Task(priority: .utility) { [weak self] in
            for await _ in stream {}
            await self?.runDidFinish(id)
        }
        return true
    }

    /// Runs every "at login" trigger.
    func runLoginTriggers() async {
        for id in plan.loginCollections {
            await startRun(id, trigger: .atLogin)
        }
    }

    // MARK: Private

    private func runDidFinish(_ id: CollectionID) async {
        runTasks[id] = nil
        guard isStarted, plan.shareMaxAgeDays[id] != nil else { return }
        await refreshHistory(id)
        armTimer()
    }
}
