import Foundation
import MacselectModel
import MacselectPorts

/// Pure helpers behind the "Options…" sheet of a collection (concept §4.5, §6.1 principle 4, §12.2):
/// file name placeholders and example, the full-image interval and the subfolder of a drive destination.
enum CollectionOptions {
    // MARK: Full image interval

    /// Allowed values for "full image every n weeks".
    static let fullImageWeeksRange = 1...52
    /// Interval suggested when the user turns the full image on.
    static let defaultFullImageWeeks = 4

    /// Whether a full image is written in continuous mode; `0` or a missing value mean "never".
    static func writesFullImage(_ action: Action) -> Bool {
        (action.fullImageEveryWeeks ?? 0) > 0
    }

    /// The interval after turning the full image on or off. Turning it on keeps a valid earlier value.
    static func fullImageWeeks(enabled: Bool, current: Int?) -> Int? {
        guard enabled else { return nil }
        if let current, fullImageWeeksRange.contains(current) { return current }
        return defaultFullImageWeeks
    }

    // MARK: File name

    /// A placeholder of the file name template, with the text the user sees in the menu.
    struct Placeholder: Identifiable {
        let token: String
        let title: LocalizedStringResource

        var id: String { token }
    }

    /// The placeholders offered in the "Insert Placeholder" menu (names as in `FileNameRendering`).
    static let placeholders: [Placeholder] = [
        Placeholder(token: "{collection}", title: LocalizedStringResource("Collection Name", bundle: .macselectUI)),
        Placeholder(
            token: "{date:yyyy-MM-dd}", title: LocalizedStringResource("Date (2026-11-30)", bundle: .macselectUI)),
        Placeholder(token: "{date:HH-mm}", title: LocalizedStringResource("Time (20-00)", bundle: .macselectUI)),
        Placeholder(token: "{counter}", title: LocalizedStringResource("Sequence Number", bundle: .macselectUI)),
        Placeholder(token: "{host}", title: LocalizedStringResource("Computer Name", bundle: .macselectUI)),
    ]

    /// The file extension that stays at the end when a placeholder is inserted.
    static let imageExtension = ".dmg"

    /// Inserts `token` at the end of the name, before a trailing `.dmg`, so the extension stays last.
    static func inserting(_ token: String, into template: String) -> String {
        guard template.lowercased().hasSuffix(imageExtension) else { return template + token }
        let name = template.dropLast(imageExtension.count)
        return name + token + template.suffix(imageExtension.count)
    }

    /// The live example below the template field, or why the template can't be used.
    enum FileNameExample: Equatable {
        case valid(String)
        case invalid(MacselectError)
    }

    /// Renders `template` for one example run through the `FileNameRendering` port.
    static func example(
        for template: String, collectionName: String, renderer: any FileNameRendering, date: Date,
        timeZone: TimeZone, hostName: String
    ) -> FileNameExample {
        if let problem = renderer.validate(template) { return .invalid(problem) }
        let context = FileNameContext(
            collectionName: collectionName, date: date, counter: 1, hostName: hostName, timeZone: timeZone)
        return .valid(renderer.render(template, context: context))
    }

    // MARK: Drive subfolder

    /// The subfolder as stored: trimmed, without leading, trailing or doubled slashes. An empty result means
    /// the top level of the drive. Returns `nil` for `.` or `..` components, which could leave the drive folder.
    static func normalizedSubfolder(_ text: String) -> String? {
        let components = text.split(separator: "/", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !components.contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        return components.joined(separator: "/")
    }

    /// Sets the subfolder of a removable drive destination; other kinds are returned unchanged.
    static func settingSubfolder(_ subfolder: String, of destination: Destination) -> Destination {
        guard case .removableVolume(let uuid, _, let eject) = destination.kind else { return destination }
        var changed = destination
        changed.kind = .removableVolume(volumeUUID: uuid, subfolder: subfolder, ejectAfterRun: eject)
        return changed
    }
}
