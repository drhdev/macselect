import Foundation
import MacselectModel

/// Schedule arithmetic incl. daylight saving changes. Implemented by B3, pure logic.
public protocol ScheduleCalculating: Sendable {
    /// Next occurrence strictly after `date`.
    func nextOccurrence(of schedule: Schedule, after date: Date, calendar: Calendar) -> Date?
    /// The most recent occurrence missed since `lastRun`, if it should be caught up now.
    func missedOccurrence(of schedule: Schedule, lastRun: Date?, now: Date, calendar: Calendar) -> Date?
}

/// Watches all triggers of all collections and starts runs (concept §4.6, §7.6). Exactly one timer for the
/// next due date; observers only for triggers that exist (CLAUDE.md 3a). Implemented by B3.
public protocol TriggerCoordinating: Sendable {
    func start(with collections: [BackupCollection]) async
    func collectionsDidChange(_ collections: [BackupCollection]) async
    func stop() async
}
