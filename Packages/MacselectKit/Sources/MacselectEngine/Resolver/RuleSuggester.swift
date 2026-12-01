import Foundation
import MacselectModel
import MacselectPorts

/// Detects families of similarly named files such as `Enpass_2026-10-01.json`, `Enpass_2026-11-30.json`
/// and proposes "always back up only the newest file of this kind" (concept §6.3). Pure logic.
///
/// A name belongs to a family when it has a fixed text part, a variable part made of digits and
/// separators (a date, time or counter) and the same suffix and extension. The suggested glob keeps the
/// fixed parts and replaces the variable part with `*`, e.g. `Enpass_*.json`.
public struct RuleSuggester: RuleSuggesting {
    /// Smallest number of files (including the added one) that counts as a family.
    public let minimumFamilySize: Int
    /// Freshness threshold of the suggested rule, as in the concept's rule sentence.
    public let suggestedMaxAgeDays: Int?

    /// - Parameters:
    ///   - minimumFamilySize: smallest family that triggers a suggestion, at least 2.
    ///   - suggestedMaxAgeDays: warning threshold for the suggested rule; `nil` for none.
    public init(minimumFamilySize: Int = 2, suggestedMaxAgeDays: Int? = 30) {
        self.minimumFamilySize = max(2, minimumFamilySize)
        self.suggestedMaxAgeDays = suggestedMaxAgeDays
    }

    public func suggestion(for file: FileItem, siblings: [FileItem], home: URL) -> RuleSuggestion? {
        guard !file.isDirectory, let shape = FileNameShape(file.name) else { return nil }
        var members: Set<String> = [ResolverPath.normalized(file.url)]
        for sibling in siblings where !sibling.isDirectory && shape.matches(sibling.name) {
            members.insert(ResolverPath.normalized(sibling.url))
        }
        guard members.count >= minimumFamilySize else { return nil }
        // Without a trailing slash, so the stored rule folder reads `~/Documents/Exports`.
        let folder = URL(
            filePath: ResolverPath.normalized(file.url.deletingLastPathComponent()), directoryHint: .notDirectory)
        let rule = Rule(
            source: SourceRef(url: folder, home: home),
            patterns: [shape.glob],
            selection: .newest(1),
            sortKey: .modificationDate,
            recursive: false,
            maxAgeDays: suggestedMaxAgeDays)
        return RuleSuggestion(label: shape.label, rule: rule, matchCount: members.count)
    }
}

/// Splits a file name into fixed prefix, variable part (digits and separators) and fixed suffix.
struct FileNameShape: Equatable {
    var prefix: String
    var suffix: String

    private static let separators: Set<Character> = ["-", "_", ".", " ", ":", "T", "t"]

    init?(_ name: String) {
        let (stem, fileExtension) = Self.split(name)
        guard let first = stem.firstIndex(where: \.isASCIIDigitCharacter),
            let last = stem.lastIndex(where: \.isASCIIDigitCharacter)
        else { return nil }
        let variable = stem[first...last]
        guard variable.allSatisfy({ $0.isASCIIDigitCharacter || Self.separators.contains($0) }) else { return nil }
        let prefix = String(stem[..<first])
        guard prefix.contains(where: \.isLetter) else { return nil }
        self.prefix = prefix
        self.suffix = String(stem[stem.index(after: last)...]) + fileExtension
    }

    /// The glob for the family, with glob characters in the fixed parts escaped.
    var glob: String { Self.escape(prefix) + "*" + Self.escape(suffix) }

    /// A readable label, e.g. `Enpass` for `Enpass_2026-11-30.json`.
    var label: String {
        let trimmed = prefix.trimmingCharacters(in: CharacterSet(charactersIn: "-_. "))
        return trimmed.isEmpty ? prefix : trimmed
    }

    /// Whether `name` has the same fixed parts and a variable part of digits and separators.
    func matches(_ name: String) -> Bool {
        guard let other = FileNameShape(name) else { return false }
        return other.prefix.lowercased() == prefix.lowercased() && other.suffix.lowercased() == suffix.lowercased()
    }

    private static func split(_ name: String) -> (stem: Substring, fileExtension: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return (name[...], "") }
        let fileExtension = name[dot...]
        // An extension made of digits only is part of the variable part, e.g. `log.2026`.
        guard !fileExtension.dropFirst().allSatisfy(\.isASCIIDigitCharacter) else { return (name[...], "") }
        return (name[..<dot], String(fileExtension))
    }

    private static func escape(_ text: String) -> String {
        var result = ""
        for character in text {
            if "*?[]\\".contains(character) { result.append("\\") }
            result.append(character)
        }
        return result
    }
}

extension Character {
    fileprivate var isASCIIDigitCharacter: Bool { isASCII && isNumber }
}
