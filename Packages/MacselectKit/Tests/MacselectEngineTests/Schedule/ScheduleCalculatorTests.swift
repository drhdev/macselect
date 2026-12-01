import Foundation
import MacselectModel
import Testing

@testable import MacselectEngine

@Suite("ScheduleCalculator")
struct ScheduleCalculatorTests {
    let calculator = ScheduleCalculator()
    let berlin = Calendar.fixed("Europe/Berlin")

    // MARK: Next occurrence

    @Test func dailyLaterTodayOrTomorrow() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let morning = try berlin.at(2027, 5, 10, 9, 0)
        #expect(
            calculator.nextOccurrence(of: schedule, after: morning, calendar: berlin)
                == (try berlin.at(2027, 5, 10, 20, 0)))
        let evening = try berlin.at(2027, 5, 10, 21, 0)
        #expect(
            calculator.nextOccurrence(of: schedule, after: evening, calendar: berlin)
                == (try berlin.at(2027, 5, 11, 20, 0)))
    }

    @Test func occurrenceIsStrictlyAfterTheDate() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let exact = try berlin.at(2027, 5, 10, 20, 0)
        #expect(
            calculator.nextOccurrence(of: schedule, after: exact, calendar: berlin)
                == (try berlin.at(2027, 5, 11, 20, 0)))
    }

    @Test func lateEveningDateFindsNextMorning() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 6, minute: 30))
        let lateEvening = try berlin.at(2027, 5, 10, 23, 59)
        #expect(
            calculator.nextOccurrence(of: schedule, after: lateEvening, calendar: berlin)
                == (try berlin.at(2027, 5, 11, 6, 30)))
    }

    @Test func weeklyOnTheGivenWeekday() throws {
        // 2027-05-10 is a Monday; weekday 7 is Saturday.
        let schedule = Schedule(frequency: .weekly(weekday: 7), time: TimeOfDay(hour: 20, minute: 0))
        let monday = try berlin.at(2027, 5, 10, 12, 0)
        #expect(
            calculator.nextOccurrence(of: schedule, after: monday, calendar: berlin)
                == (try berlin.at(2027, 5, 15, 20, 0)))
        let saturdayLate = try berlin.at(2027, 5, 15, 21, 0)
        #expect(
            calculator.nextOccurrence(of: schedule, after: saturdayLate, calendar: berlin)
                == (try berlin.at(2027, 5, 22, 20, 0)))
    }

    @Test func monthlyUsesTheLastDayOfShorterMonths() throws {
        let schedule = Schedule(frequency: .monthly(day: 31), time: TimeOfDay(hour: 8, minute: 0))
        #expect(
            calculator.nextOccurrence(of: schedule, after: try berlin.at(2027, 2, 1, 0, 0), calendar: berlin)
                == (try berlin.at(2027, 2, 28, 8, 0)))
        #expect(
            calculator.nextOccurrence(of: schedule, after: try berlin.at(2028, 2, 1, 0, 0), calendar: berlin)
                == (try berlin.at(2028, 2, 29, 8, 0)))
        #expect(
            calculator.nextOccurrence(of: schedule, after: try berlin.at(2027, 4, 30, 9, 0), calendar: berlin)
                == (try berlin.at(2027, 5, 31, 8, 0)))
    }

    @Test func monthlyOnAnOrdinaryDay() throws {
        let schedule = Schedule(frequency: .monthly(day: 15), time: TimeOfDay(hour: 8, minute: 0))
        #expect(
            calculator.nextOccurrence(of: schedule, after: try berlin.at(2027, 12, 20, 0, 0), calendar: berlin)
                == (try berlin.at(2028, 1, 15, 8, 0)))
    }

    @Test(arguments: [Schedule.Frequency.weekly(weekday: 0), .weekly(weekday: 8), .monthly(day: 0), .monthly(day: 32)])
    func invalidSchedulesHaveNoOccurrence(frequency: Schedule.Frequency) throws {
        let schedule = Schedule(frequency: frequency, time: TimeOfDay(hour: 8, minute: 0))
        let now = try berlin.at(2027, 5, 10, 12, 0)
        #expect(calculator.nextOccurrence(of: schedule, after: now, calendar: berlin) == nil)
        #expect(calculator.missedOccurrence(of: schedule, lastRun: .distantPast, now: now, calendar: berlin) == nil)
    }

    // MARK: Daylight saving

    @Test func wallClockTimeStaysAcrossDaylightSavingChanges() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        // Clocks spring forward on 2027-03-28 and fall back on 2027-10-31 in Berlin.
        let beforeSpring = try berlin.at(2027, 3, 27, 21, 0)
        let spring = try #require(calculator.nextOccurrence(of: schedule, after: beforeSpring, calendar: berlin))
        #expect(spring == (try berlin.at(2027, 3, 28, 20, 0)))
        #expect(spring.timeIntervalSince(try berlin.at(2027, 3, 27, 20, 0)) == 23 * 3600)

        let beforeAutumn = try berlin.at(2027, 10, 30, 21, 0)
        let autumn = try #require(calculator.nextOccurrence(of: schedule, after: beforeAutumn, calendar: berlin))
        #expect(autumn == (try berlin.at(2027, 10, 31, 20, 0)))
        #expect(autumn.timeIntervalSince(try berlin.at(2027, 10, 30, 20, 0)) == 25 * 3600)
    }

    @Test func skippedTimeMovesToTheNextExistingTime() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 2, minute: 30))
        let before = try berlin.at(2027, 3, 27, 12, 0)
        let occurrence = try #require(calculator.nextOccurrence(of: schedule, after: before, calendar: berlin))
        let components = berlin.dateComponents([.year, .month, .day, .hour, .minute], from: occurrence)
        #expect(components.day == 28)
        #expect(components.hour == 3)
        #expect(components.minute == 0)
    }

    @Test func repeatedTimeRunsOnlyOnce() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 2, minute: 30))
        let before = try berlin.at(2027, 10, 30, 12, 0)
        let first = try #require(calculator.nextOccurrence(of: schedule, after: before, calendar: berlin))
        #expect(berlin.component(.day, from: first) == 31)
        #expect(berlin.timeZone.isDaylightSavingTime(for: first))
        let next = try #require(calculator.nextOccurrence(of: schedule, after: first, calendar: berlin))
        #expect(berlin.component(.day, from: next) == 1)
        #expect(berlin.component(.hour, from: next) == 2)
    }

    // MARK: Missed occurrences

    @Test func missedOccurrenceSinceLastRun() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let lastRun = try berlin.at(2027, 5, 9, 20, 0)
        let now = try berlin.at(2027, 5, 10, 22, 0)
        #expect(
            calculator.missedOccurrence(of: schedule, lastRun: lastRun, now: now, calendar: berlin)
                == (try berlin.at(2027, 5, 10, 20, 0)))
    }

    @Test func severalMissedOccurrencesGiveTheMostRecentOnly() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let lastRun = try berlin.at(2027, 5, 1, 20, 0)
        let now = try berlin.at(2027, 5, 10, 9, 0)
        #expect(
            calculator.missedOccurrence(of: schedule, lastRun: lastRun, now: now, calendar: berlin)
                == (try berlin.at(2027, 5, 9, 20, 0)))
    }

    @Test func nothingMissedAfterARecentRun() throws {
        let schedule = Schedule(frequency: .weekly(weekday: 7), time: TimeOfDay(hour: 20, minute: 0))
        let lastRun = try berlin.at(2027, 5, 15, 20, 1)
        let now = try berlin.at(2027, 5, 18, 9, 0)
        #expect(calculator.missedOccurrence(of: schedule, lastRun: lastRun, now: now, calendar: berlin) == nil)
    }

    @Test func catchUpOffOrNoReferenceMeansNothingMissed() throws {
        let now = try berlin.at(2027, 5, 10, 22, 0)
        let lastRun = try berlin.at(2027, 5, 1, 20, 0)
        let off = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0), catchUp: false)
        #expect(calculator.missedOccurrence(of: off, lastRun: lastRun, now: now, calendar: berlin) == nil)
        let on = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        #expect(calculator.missedOccurrence(of: on, lastRun: nil, now: now, calendar: berlin) == nil)
    }

    @Test func missedMonthlyOccurrenceOnTheLastDay() throws {
        let schedule = Schedule(frequency: .monthly(day: 31), time: TimeOfDay(hour: 8, minute: 0))
        let lastRun = try berlin.at(2027, 3, 31, 8, 0)
        let now = try berlin.at(2027, 5, 2, 9, 0)
        #expect(
            calculator.missedOccurrence(of: schedule, lastRun: lastRun, now: now, calendar: berlin)
                == (try berlin.at(2027, 4, 30, 8, 0)))
    }

    @Test func occurrenceExactlyNowCountsAsMissed() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let now = try berlin.at(2027, 5, 10, 20, 0)
        let lastRun = try berlin.at(2027, 5, 9, 20, 0)
        #expect(calculator.missedOccurrence(of: schedule, lastRun: lastRun, now: now, calendar: berlin) == now)
    }
}

// MARK: - Helpers

extension Calendar {
    static func fixed(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
        try #require(date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }
}
