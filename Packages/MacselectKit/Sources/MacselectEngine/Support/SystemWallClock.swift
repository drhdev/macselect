import Foundation
import MacselectModel
import MacselectPorts

/// The standard clock: real time with tolerant sleeping (CLAUDE.md 3a).
public struct SystemWallClock: WallClock {
    public init() {}

    public var now: Date { Date() }

    public var calendar: Calendar { Calendar.autoupdatingCurrent }

    /// Upper bound for the tolerance so a weekly schedule does not drift by hours (E25).
    static let maximumTolerance = Duration.seconds(60)

    public func sleep(until date: Date, tolerance: Duration) async throws(MacselectError) {
        let interval = date.timeIntervalSinceNow
        guard interval > 0 else { return }
        do {
            try await Task.sleep(
                for: .seconds(interval), tolerance: Self.effectiveTolerance(tolerance, interval: interval))
        } catch {
            throw .cancelled
        }
    }

    /// At least 10 % of the interval and 1 s (CLAUDE.md 3a), at most `maximumTolerance`.
    static func effectiveTolerance(_ requested: Duration, interval: TimeInterval) -> Duration {
        let minimum = max(Duration.seconds(1), Duration.seconds(interval * 0.1))
        return min(max(requested, minimum), maximumTolerance)
    }
}
