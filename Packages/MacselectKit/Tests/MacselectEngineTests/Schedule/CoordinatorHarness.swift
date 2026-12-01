import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

/// A coordinator wired to fakes, plus helpers to wait for asynchronous effects.
struct CoordinatorHarness {
    let clock: ManualClock
    let runner: StubRunExecutor
    let history: InMemoryHistoryStore
    let volumes = FakeVolumeObserver()
    let reachability = FakeReachability()
    let events = FakeSystemEvents()
    let coordinator: TriggerCoordinator

    init(
        now: Date, records: [RunRecord] = [], runner: StubRunExecutor = StubRunExecutor(),
        timing: TriggerCoordinator.Timing = .init()
    ) {
        clock = ManualClock(now: now)
        self.runner = runner
        history = InMemoryHistoryStore(records: records)
        coordinator = TriggerCoordinator(
            clock: clock, runner: runner, history: history, volumes: volumes, reachability: reachability,
            systemEvents: events, timing: timing)
    }

    /// Triggers of all runs handed to the executor so far.
    var triggers: [RunTrigger] { runner.receivedRequests.map(\.trigger) }

    /// Triggers of the runs of one collection.
    func triggers(of collection: BackupCollection) -> [RunTrigger] {
        runner.receivedRequests.filter { $0.collection.id == collection.id }.map(\.trigger)
    }

    /// Waits until `condition` holds, at most about two seconds.
    func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<1000 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return await condition()
    }

    /// Gives pending tasks time to run, before asserting that something did not happen.
    func settle() async {
        try? await Task.sleep(for: .milliseconds(50))
    }

    /// Waits for the single timer to be pending in the clock.
    func timerIsPending() async -> Bool {
        await eventually { clock.pendingSleepers == 1 }
    }
}

// MARK: - Fixtures

extension Calendar {
    static let gmt: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}

func gmt(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
    try #require(
        Calendar.gmt.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
}

func successfulRecord(of collection: BackupCollection, at date: Date, outcome: RunOutcome = .succeeded) -> RunRecord {
    RunRecord(
        id: RunID(), collectionID: collection.id, trigger: .manual, startedAt: date,
        finishedAt: date.addingTimeInterval(60), outcome: outcome, fileCount: 1, totalBytes: 1, destinations: [],
        issues: [], password: PasswordStamp(ref: .default, version: 1))
}

func shareCollection(maxAgeDays: Int = 7) throws -> BackupCollection {
    let url = try #require(URL(string: "smb://nas.local/backup"))
    return BackupCollection(
        name: "Share", destinations: [Destination(kind: .networkShare(url: url, username: nil))],
        triggers: [.shareReachable(maxAgeDays: maxAgeDays)])
}

func volume(uuid: String?) -> VolumeInfo {
    VolumeInfo(
        name: "USB Stick", uuid: uuid, mountPoint: URL(filePath: "/Volumes/USB Stick"), fileSystem: .apfs,
        availableBytes: 1, totalBytes: 1, isInternal: false, isRemovable: true, isNetwork: false)
}
