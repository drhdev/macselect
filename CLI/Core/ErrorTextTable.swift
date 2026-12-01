import Foundation

/// The model's compiled error texts in one language, read straight from `MacselectKit_MacselectModel.bundle`
/// without going through `Bundle.module` (E16).
nonisolated struct ErrorTextTable: Equatable, Sendable {
    /// The localization the texts come from, e.g. `de`.
    var language: String
    /// Formats numbers and sizes inside the texts.
    var locale: Locale
    /// Key → format string, from `<language>.lproj/Localizable.strings`.
    var formats: [String: String]

    init(language: String, locale: Locale, formats: [String: String]) {
        self.language = language
        self.locale = locale
        self.formats = formats
    }

    /// Reads the table of the first of `preferredLanguages` the bundle has, falling back to its development
    /// language and then English.
    /// - Parameters:
    ///   - bundleURL: the `MacselectKit_MacselectModel.bundle` folder.
    ///   - preferredLanguages: the user's languages, most preferred first (`Locale.preferredLanguages`).
    ///   - locale: formats numbers and sizes; usually `Locale.current`.
    /// - Returns: `nil` when the folder is no bundle or holds no readable table.
    static func load(bundleURL: URL, preferredLanguages: [String], locale: Locale) -> ErrorTextTable? {
        guard let bundle = Bundle(url: bundleURL) else { return nil }
        var candidates = Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: preferredLanguages)
        candidates += [bundle.developmentLocalization, "en"].compactMap { $0 }
        for language in candidates {
            guard
                let url = bundle.url(
                    forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language),
                let formats = readStrings(at: url), !formats.isEmpty
            else { continue }
            return ErrorTextTable(language: language, locale: locale, formats: formats)
        }
        return nil
    }

    /// Fills `spec` from the table, or from its English text when the key is missing.
    func text(for spec: ErrorTextSpec) -> String {
        Self.format(formats[spec.key] ?? spec.englishFormat, arguments: spec.arguments, locale: locale)
    }

    /// Fills a `printf` format string. Sizes are formatted for `locale`.
    static func format(_ format: String, arguments: [ErrorTextSpec.Argument], locale: Locale) -> String {
        guard !arguments.isEmpty else { return format }
        let values: [any CVarArg] = arguments.map { argument in
            switch argument {
            case .text(let text): text
            case .integer(let value): value
            case .int32(let value): value
            case .byteCount(let bytes): bytes.formatted(.byteCount(style: .file).locale(locale))
            }
        }
        return String(format: format, locale: locale, arguments: values)
    }

    // MARK: Private

    /// Compiled string tables are property lists (XML or binary); text tables are accepted as well.
    private static func readStrings(at url: URL) -> [String: String]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let table = plist as? [String: String]
        {
            return table
        }
        return nil
    }
}
