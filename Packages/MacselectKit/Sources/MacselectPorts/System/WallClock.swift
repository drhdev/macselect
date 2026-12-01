import Foundation
import MacselectModel

/// Time source, replaceable by a manual clock in tests. The standard implementation lives in the engine.
public protocol WallClock: Sendable {
    var now: Date { get }
    var calendar: Calendar { get }
    /// Sleeps until `date` with the given tolerance (CLAUDE.md 3a: tolerance ≥ 10 % or ≥ 1 s).
    /// Throws `cancelled` when the task is cancelled.
    func sleep(until date: Date, tolerance: Duration) async throws(MacselectError)
}
