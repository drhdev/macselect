import Foundation
import MacselectModel
import MacselectPorts

/// Schedule arithmetic on a calendar (concept §4.6). Pure logic without side effects.
///
/// Rules:
/// - Times are wall-clock times in the calendar's time zone, so a daily 20:00 stays 20:00 across daylight
///   saving changes.
/// - A time that does not exist on a day (skipped hour when clocks spring forward) moves to the next existing
///   time, e.g. 02:30 becomes 03:00.
/// - A time that exists twice (repeated hour when clocks fall back) counts once, at its first occurrence.
/// - A monthly day that a month does not have (e.g. the 31st in April) uses the last day of that month.
/// - Invalid schedules (weekday outside 1…7, day outside 1…31) have no occurrences.
public struct ScheduleCalculator: ScheduleCalculating {
    /// Days searched in either direction. Every valid schedule matches at least once in 31 days.
    private static let searchWindowDays = 62

    public init() {}

    /// The next occurrence strictly after `date`, or `nil` for an invalid schedule.
    public func nextOccurrence(of schedule: Schedule, after date: Date, calendar: Calendar) -> Date? {
        guard schedule.frequency.isValid, var day = calendar.noon(of: date) else { return nil }
        for _ in 0...Self.searchWindowDays {
            if let occurrence = occurrence(of: schedule, onDayOf: day, calendar: calendar), occurrence > date {
                return occurrence
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }

    /// The most recent occurrence at or before `now` that happened after `lastRun`, if catch-up is enabled.
    ///
    /// Only the most recent missed occurrence is returned, so several missed occurrences lead to a single
    /// catch-up run. Without a previous run (`lastRun == nil`) there is no reference point and nothing is
    /// caught up; the first run happens at the next occurrence.
    public func missedOccurrence(of schedule: Schedule, lastRun: Date?, now: Date, calendar: Calendar) -> Date? {
        guard schedule.catchUp, let lastRun, lastRun < now,
            let latest = previousOccurrence(of: schedule, atOrBefore: now, calendar: calendar), latest > lastRun
        else { return nil }
        return latest
    }

    /// The latest occurrence at or before `date`, or `nil` for an invalid schedule.
    func previousOccurrence(of schedule: Schedule, atOrBefore date: Date, calendar: Calendar) -> Date? {
        guard schedule.frequency.isValid, var day = calendar.noon(of: date) else { return nil }
        for _ in 0...Self.searchWindowDays {
            if let occurrence = occurrence(of: schedule, onDayOf: day, calendar: calendar), occurrence <= date {
                return occurrence
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
            day = previous
        }
        return nil
    }

    // MARK: Private

    /// The occurrence on the calendar day containing `day`, or `nil` if the schedule does not match that day.
    private func occurrence(of schedule: Schedule, onDayOf day: Date, calendar: Calendar) -> Date? {
        let components = calendar.dateComponents([.weekday, .day], from: day)
        switch schedule.frequency {
        case .daily:
            break
        case .weekly(let weekday):
            guard components.weekday == weekday else { return nil }
        case .monthly(let dayOfMonth):
            guard let daysInMonth = calendar.range(of: .day, in: .month, for: day)?.count,
                components.day == min(dayOfMonth, daysInMonth)
            else { return nil }
        }
        return calendar.date(
            bySettingHour: schedule.time.hour, minute: schedule.time.minute, second: 0, of: day,
            matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}

// MARK: - Helpers

extension Schedule.Frequency {
    fileprivate var isValid: Bool {
        switch self {
        case .daily: true
        case .weekly(let weekday): (1...7).contains(weekday)
        case .monthly(let day): (1...31).contains(day)
        }
    }
}

extension Calendar {
    /// Noon of the day containing `date`; noon exists on every day, unlike midnight in some time zones.
    fileprivate func noon(of date: Date) -> Date? {
        self.date(bySettingHour: 12, minute: 0, second: 0, of: date)
    }
}
