import Foundation
import MacselectModel
import MacselectPorts

/// Display texts of the window frame: chip values, schedule sentences, retention and destination names.
/// Pure functions, so they are testable with a fixed locale and calendar.
enum FrameText {
    // MARK: Schedule

    /// The time of day, formatted for the locale ("8:00 PM", "20:00").
    static func time(_ time: TimeOfDay, calendar: Calendar, locale: Locale) -> String {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = 2026
        components.month = 1
        components.day = 1
        components.hour = time.hour
        components.minute = time.minute
        guard let date = calendar.date(from: components) else { return "" }
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// Localized weekday name; `weekday` as in `Calendar` (1 = Sunday).
    static func weekdayName(_ weekday: Int, calendar: Calendar, locale: Locale) -> String {
        var localized = calendar
        localized.locale = locale
        let symbols = localized.weekdaySymbols
        guard (1...symbols.count).contains(weekday) else { return "" }
        return symbols[weekday - 1]
    }

    /// A sentence such as "Daily at 8:00 PM" or "Sundays at 8:00 PM".
    static func schedule(_ schedule: Schedule, calendar: Calendar, locale: Locale) -> String {
        let timeText = time(schedule.time, calendar: calendar, locale: locale)
        let resource: LocalizedStringResource =
            switch schedule.frequency {
            case .daily:
                LocalizedStringResource("Daily at \(timeText)", bundle: .macselectUI)
            case .weekly(let weekday):
                LocalizedStringResource(
                    "Every \(weekdayName(weekday, calendar: calendar, locale: locale)) at \(timeText)",
                    bundle: .macselectUI)
            case .monthly(let day):
                LocalizedStringResource("Monthly on day \(day) at \(timeText)", bundle: .macselectUI)
            }
        return string(resource, locale: locale)
    }

    /// Value of the "When" chip: all active triggers as a list, or "Manually".
    static func whenSummary(_ settings: TriggerSettings, calendar: Calendar, locale: Locale) -> String {
        var parts: [String] = []
        if let schedule = settings.schedule {
            parts.append(Self.schedule(schedule, calendar: calendar, locale: locale))
        }
        if !settings.volumeUUIDs.isEmpty {
            parts.append(
                string(LocalizedStringResource("When the drive is connected", bundle: .macselectUI), locale: locale))
        }
        if settings.shareReachableMaxAgeDays != nil {
            parts.append(
                string(LocalizedStringResource("When the NAS is reachable", bundle: .macselectUI), locale: locale))
        }
        if settings.atLogin {
            parts.append(string(LocalizedStringResource("At login", bundle: .macselectUI), locale: locale))
        }
        guard !parts.isEmpty else {
            return string(LocalizedStringResource("Manually", bundle: .macselectUI), locale: locale)
        }
        return parts.formatted(.list(type: .and).locale(locale))
    }

    // MARK: Destinations

    /// A local name for a destination, used until the destination port answers and in the history.
    static func destinationName(_ destination: Destination, home: URL) -> String {
        switch destination.kind {
        case .localFolder(let ref):
            return HomeDirectoryPath.abbreviate(
                ref.resolvedURL(home: home).path(percentEncoded: false), home: home.path(percentEncoded: false))
        case .removableVolume(_, let subfolder, _):
            let drive = string(LocalizedStringResource("Drive", bundle: .macselectUI), locale: .current)
            return subfolder.isEmpty ? drive : "\(drive) › \(subfolder)"
        case .networkShare(let url, _):
            return (url.host() ?? "") + url.path(percentEncoded: false)
        }
    }

    /// SF Symbol for the kind of destination.
    static func destinationSymbol(_ destination: Destination) -> String {
        switch destination.kind {
        case .localFolder: "folder"
        case .removableVolume: "externaldrive"
        case .networkShare: "server.rack"
        }
    }

    /// Value of the "Where" chip: the names joined, or "Not set".
    static func whereSummary(_ names: [String], locale: Locale) -> String {
        guard !names.isEmpty else {
            return string(LocalizedStringResource("Not set", bundle: .macselectUI), locale: locale)
        }
        return names.joined(separator: " · ")
    }

    // MARK: Retention

    static func retention(_ retention: Retention) -> LocalizedStringResource {
        switch retention {
        case .keepLast(let count): LocalizedStringResource("Keep the last \(count)", bundle: .macselectUI)
        case .keepOnlyLatest: LocalizedStringResource("Keep only the latest", bundle: .macselectUI)
        case .keepAll: LocalizedStringResource("Keep all", bundle: .macselectUI)
        }
    }

    // MARK: Helpers

    static func string(_ resource: LocalizedStringResource, locale: Locale) -> String {
        var localized = resource
        localized.locale = locale
        return String(localized: localized)
    }
}
