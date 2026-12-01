import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// A clock that only moves when the test calls `advance(by:)` or `set(_:)`.
public final class ManualClock: WallClock, Sendable {
    private struct Sleeper {
        var deadline: Date
        var continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var now: Date
        var sleepers: [UUID: Sleeper] = [:]
        var cancelled: Set<UUID> = []
    }

    private let state: Mutex<State>
    public let calendar: Calendar

    public init(now: Date = Date(timeIntervalSince1970: 1_796_000_000), timeZone: TimeZone = .gmt) {
        state = Mutex(State(now: now))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    public var now: Date { state.withLock { $0.now } }

    /// Number of tasks currently sleeping, to verify that exactly one timer is pending.
    public var pendingSleepers: Int { state.withLock { $0.sleepers.count } }

    public func sleep(until date: Date, tolerance: Duration) async throws(MacselectError) {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state -> Bool in
                    if date <= state.now || state.cancelled.contains(id) { return true }
                    state.sleepers[id] = Sleeper(deadline: date, continuation: continuation)
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        } onCancel: {
            let sleeper = state.withLock { state in
                state.cancelled.insert(id)
                return state.sleepers.removeValue(forKey: id)
            }
            sleeper?.continuation.resume()
        }
        let wasCancelled = state.withLock { $0.cancelled.remove(id) != nil }
        if wasCancelled || Task.isCancelled { throw .cancelled }
    }

    public func advance(by interval: TimeInterval) {
        set(now.addingTimeInterval(interval))
    }

    public func set(_ date: Date) {
        let due = state.withLock { state -> [Sleeper] in
            state.now = date
            let dueIDs = state.sleepers.filter { $0.value.deadline <= date }.map(\.key)
            return dueIDs.compactMap { state.sleepers.removeValue(forKey: $0) }
        }
        for sleeper in due { sleeper.continuation.resume() }
    }
}
