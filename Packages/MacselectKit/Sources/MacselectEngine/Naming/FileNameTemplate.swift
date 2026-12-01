import Foundation

/// A parsed file name template such as `{collection}_{date:yyyy-MM-dd_HH-mm}.dmg` (concept §4.5).
///
/// Placeholders (names are case-insensitive):
/// - `{collection}`: name of the collection
/// - `{date}` or `{date:<pattern>}`: run date with a Unicode date pattern, default `yyyy-MM-dd_HH-mm`
/// - `{counter}` or `{counter:<width>}`: sequence number, optionally zero-padded to `width` digits (1–9)
/// - `{host}`: name of this Mac
struct FileNameTemplate: Equatable, Sendable {
    enum Token: Equatable, Sendable {
        case literal(String)
        case collection
        case date(pattern: String)
        case counter(width: Int?)
        case host
    }

    /// Why a template is unusable. The reason is English; the model has no localized case for it yet.
    enum Problem: Equatable, Sendable {
        case empty
        case unbalancedBrace
        case unknownPlaceholder(String)
        case invalidCounterWidth(String)
        case emptyDatePattern

        var reason: String {
            switch self {
            case .empty: "The file name template is empty."
            case .unbalancedBrace: "A placeholder in the file name template is missing “{” or “}”."
            case .unknownPlaceholder(let name):
                "“{\(name)}” is not a known placeholder. Use {collection}, {date:…}, {counter} or {host}."
            case .invalidCounterWidth(let value): "“\(value)” is not a valid counter width (1–9)."
            case .emptyDatePattern: "The date placeholder needs a pattern, for example {date:yyyy-MM-dd}."
            }
        }
    }

    static let defaultDatePattern = "yyyy-MM-dd_HH-mm"

    var tokens: [Token]

    /// Strict parsing for validation: the first problem found, or the template.
    static func parse(_ template: String) -> Result<FileNameTemplate, FileNameTemplateError> {
        guard !template.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(FileNameTemplateError(problem: .empty))
        }
        var tokens: [Token] = []
        var literal = ""
        var placeholder: String?
        for character in template {
            switch (character, placeholder) {
            case ("{", nil):
                placeholder = ""
            case ("{", .some), ("}", nil):
                return .failure(FileNameTemplateError(problem: .unbalancedBrace))
            case ("}", .some(let content)):
                switch token(for: content) {
                case .success(let token):
                    if !literal.isEmpty { tokens.append(.literal(literal)) }
                    literal = ""
                    tokens.append(token)
                case .failure(let error):
                    return .failure(error)
                }
                placeholder = nil
            case (_, .some(let content)):
                placeholder = content + String(character)
            case (_, nil):
                literal.append(character)
            }
        }
        guard placeholder == nil else { return .failure(FileNameTemplateError(problem: .unbalancedBrace)) }
        if !literal.isEmpty { tokens.append(.literal(literal)) }
        return .success(FileNameTemplate(tokens: tokens))
    }

    /// Lenient parsing for rendering: anything that is not a valid placeholder stays literal text.
    static func lenient(_ template: String) -> FileNameTemplate {
        var tokens: [Token] = []
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            let before = rest[..<open]
            let afterOpen = rest[rest.index(after: open)...]
            guard let close = afterOpen.firstIndex(where: { $0 == "}" || $0 == "{" }), afterOpen[close] == "}",
                case .success(let token) = token(for: String(afterOpen[..<close]))
            else {
                tokens.append(.literal(String(rest[...open])))
                rest = afterOpen
                continue
            }
            if !before.isEmpty { tokens.append(.literal(String(before))) }
            tokens.append(token)
            rest = afterOpen[afterOpen.index(after: close)...]
        }
        if !rest.isEmpty { tokens.append(.literal(String(rest))) }
        return FileNameTemplate(tokens: tokens.mergingLiterals())
    }

    private static func token(for content: String) -> Result<Token, FileNameTemplateError> {
        let parts = content.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = parts.first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        let argument = parts.count > 1 ? String(parts[1]) : nil
        switch (name, argument) {
        case ("collection", nil): return .success(.collection)
        case ("host", nil): return .success(.host)
        case ("date", nil): return .success(.date(pattern: defaultDatePattern))
        case ("date", .some(let pattern)):
            guard !pattern.isEmpty else { return .failure(FileNameTemplateError(problem: .emptyDatePattern)) }
            return .success(.date(pattern: pattern))
        case ("counter", nil): return .success(.counter(width: nil))
        case ("counter", .some(let value)):
            guard let width = Int(value.trimmingCharacters(in: .whitespaces)), (1...9).contains(width) else {
                return .failure(FileNameTemplateError(problem: .invalidCounterWidth(value)))
            }
            return .success(.counter(width: width))
        default:
            return .failure(FileNameTemplateError(problem: .unknownPlaceholder(content)))
        }
    }
}

/// Error wrapper so `FileNameTemplate.Problem` can be used with `Result`.
struct FileNameTemplateError: Error, Equatable {
    var problem: FileNameTemplate.Problem
}

extension [FileNameTemplate.Token] {
    fileprivate func mergingLiterals() -> [FileNameTemplate.Token] {
        reduce(into: []) { result, token in
            if case .literal(let next) = token, case .literal(let previous) = result.last {
                result[result.count - 1] = .literal(previous + next)
            } else {
                result.append(token)
            }
        }
    }
}
