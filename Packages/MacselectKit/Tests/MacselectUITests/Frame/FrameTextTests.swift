import Foundation
import MacselectModel
import Testing

@testable import MacselectUI

@Suite("FrameText")
struct FrameTextTests {
    private let locale = Locale(identifier: "en_US")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func timeIsFormattedForTheLocale() {
        let text = FrameText.time(TimeOfDay(hour: 20, minute: 5), calendar: calendar, locale: locale)
        #expect(text.contains("8:05"))
        let german = FrameText.time(
            TimeOfDay(hour: 20, minute: 5), calendar: calendar, locale: Locale(identifier: "de_DE"))
        #expect(german.contains("20:05"))
    }

    @Test func weekdayNamesFollowCalendarNumbering() {
        #expect(FrameText.weekdayName(1, calendar: calendar, locale: locale) == "Sunday")
        #expect(FrameText.weekdayName(7, calendar: calendar, locale: locale) == "Saturday")
        #expect(FrameText.weekdayName(8, calendar: calendar, locale: locale).isEmpty)
    }

    @Test func scheduleSentenceNamesFrequencyAndTime() {
        let daily = FrameText.schedule(
            Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0)), calendar: calendar, locale: locale)
        #expect(daily.hasPrefix("Daily at"))
        #expect(daily.contains("8:00"))
        let weekly = FrameText.schedule(
            Schedule(frequency: .weekly(weekday: 1), time: TimeOfDay(hour: 9, minute: 30)), calendar: calendar,
            locale: locale)
        #expect(weekly.contains("Sunday"))
        let monthly = FrameText.schedule(
            Schedule(frequency: .monthly(day: 15), time: TimeOfDay(hour: 9, minute: 30)), calendar: calendar,
            locale: locale)
        #expect(monthly.contains("15"))
    }

    @Test func whenSummaryListsActiveTriggersOrSaysManually() {
        #expect(FrameText.whenSummary(TriggerSettings(), calendar: calendar, locale: locale) == "Manually")
        let summary = FrameText.whenSummary(
            TriggerSettings(volumeUUIDs: ["A"], atLogin: true), calendar: calendar, locale: locale)
        #expect(summary == "When the drive is connected and At login")
    }

    @Test func whereSummaryJoinsNames() {
        #expect(FrameText.whereSummary([], locale: locale) == "Not set")
        #expect(FrameText.whereSummary(["NAS", "KEY-01"], locale: locale) == "NAS · KEY-01")
    }

    @Test func destinationNamesNeedNoSystemAccess() throws {
        let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)
        let folder = Destination(kind: .localFolder(SourceRef(path: "~/Backups")))
        #expect(FrameText.destinationName(folder, home: home) == "~/Backups")
        let url = try #require(URL(string: "smb://nas.local/backup"))
        #expect(
            FrameText.destinationName(Destination(kind: .networkShare(url: url, username: nil)), home: home)
                == "nas.local/backup")
        #expect(FrameText.destinationSymbol(folder) == "folder")
    }
}
