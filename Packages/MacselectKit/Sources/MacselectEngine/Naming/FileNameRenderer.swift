import Foundation
import MacselectModel
import MacselectPorts

/// Renders image file names from templates like `{collection}_{date:yyyy-MM-dd_HH-mm}.dmg` (concept §4.5).
/// See `FileNameTemplate` for the placeholders and `FileNameSanitizer` for the cleanup of the result.
public struct FileNameRenderer: FileNameRendering {
    private let sanitizer: FileNameSanitizer

    public init(sanitizer: FileNameSanitizer = FileNameSanitizer()) {
        self.sanitizer = sanitizer
    }

    /// The file name for one run. Dates use the POSIX locale and the Gregorian calendar, so names do not
    /// depend on the user's language. Invalid placeholders stay as literal text; `validate(_:)` reports them.
    public func render(_ template: String, context: FileNameContext) -> String {
        let text = FileNameTemplate.lenient(template).tokens.map { token in
            switch token {
            case .literal(let text): text
            case .collection: context.collectionName
            case .host: context.hostName
            case .date(let pattern): Self.format(context.date, pattern: pattern, timeZone: context.timeZone)
            case .counter(let width): Self.format(context.counter, width: width)
            }
        }
        return sanitizer.sanitize(text.joined())
    }

    /// `nil` for a usable template, otherwise an error whose reason explains the problem.
    public func validate(_ template: String) -> MacselectError? {
        switch FileNameTemplate.parse(template) {
        case .success: nil
        case .failure(let error): .invalidFileNameTemplate(reason: error.problem.reason)
        }
    }

    /// Whether `fileName` could have been rendered from `template` for this collection and Mac, at any date
    /// and counter. Used together with the marker attribute to recognize images macselect created
    /// (`DestinationFile.isMacselectImage`). Names shortened while sanitizing never match, so in doubt a file
    /// is kept, never deleted.
    public func matches(_ fileName: String, template: String, collectionName: String, hostName: String) -> Bool {
        guard case .success(let parsed) = FileNameTemplate.parse(template) else { return false }
        let pattern = parsed.tokens.map { token in
            switch token {
            case .literal(let text): Self.escaped(text)
            case .collection: Self.escaped(collectionName)
            case .host: Self.escaped(hostName)
            case .date: ".+?"
            case .counter: "[0-9]+"
            }
        }.joined()
        guard let regex = try? Regex(pattern).ignoresCase() else { return false }
        let candidate = fileName.precomposedStringWithCanonicalMapping
        return (try? regex.wholeMatch(in: candidate)) != nil
    }

    // MARK: - Helpers

    private static func escaped(_ text: String) -> String {
        NSRegularExpression.escapedPattern(for: FileNameSanitizer.replacingForbiddenCharacters(in: text))
    }

    private static func format(_ date: Date, pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    private static func format(_ counter: Int, width: Int?) -> String {
        let digits = String(abs(counter))
        let padded = String(repeating: "0", count: max((width ?? 0) - digits.count, 0)) + digits
        return counter < 0 ? "-" + padded : padded
    }
}
