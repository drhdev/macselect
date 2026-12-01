import Foundation
import MacselectModel
import MacselectPorts

/// The standard clock: real time with tolerant sleeping (CLAUDE.md 3a).
public struct SystemWallClock: WallClock {
    public init() {}

    public var now: Date { Date() }

    public var calendar: Calendar { Calendar.autoupdatingCurrent }

    public func sleep(until date: Date, tolerance: Duration) async throws(MacselectError) {
        let interval = date.timeIntervalSinceNow
        guard interval > 0 else { return }
        let minimumTolerance = max(Duration.seconds(1), Duration.seconds(interval * 0.1))
        do {
            try await Task.sleep(for: .seconds(interval), tolerance: max(tolerance, minimumTolerance))
        } catch {
            throw .cancelled
        }
    }
}
