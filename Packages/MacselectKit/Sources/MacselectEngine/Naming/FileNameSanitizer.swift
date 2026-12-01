import Foundation

/// Makes a string usable as a file name on every destination macselect writes to: APFS, Mac OS Extended,
/// exFAT, FAT32 and SMB/NFS shares (e.g. a Synology NAS).
///
/// - Characters forbidden on any of them (`/ \ : * ? " < > |` and control characters) become `-`.
/// - The name is Unicode-normalized (NFC), surrounding white space and leading dots (hidden files) are removed,
///   and trailing dots and spaces too (not allowed on SMB/FAT).
/// - The name is shortened to `maximumBytes` UTF-8 bytes, keeping the extension. The default leaves room for
///   the `.partial` suffix used while transferring.
/// - An empty result becomes `macselect`.
public struct FileNameSanitizer: Sendable {
    /// File systems allow 255 bytes; 240 leave room for `.partial`.
    public static let defaultMaximumBytes = 240
    public static let fallbackName = "macselect"
    static let replacement: Character = "-"

    public var maximumBytes: Int

    public init(maximumBytes: Int = FileNameSanitizer.defaultMaximumBytes) {
        self.maximumBytes = max(maximumBytes, 16)
    }

    /// The cleaned-up file name.
    public func sanitize(_ name: String) -> String {
        var cleaned = Self.replacingForbiddenCharacters(in: name)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = String(cleaned.drop { $0 == "." || $0.isWhitespace })
        while let last = cleaned.last, last == "." || last.isWhitespace {
            cleaned.removeLast()
        }
        let (stem, fileExtension) = Self.split(cleaned)
        let usableStem = stem.isEmpty ? Self.fallbackName : stem
        return Self.truncated(stem: usableStem, fileExtension: fileExtension, maximumBytes: maximumBytes)
    }

    /// Only replaces forbidden characters and normalizes; no trimming or shortening.
    /// Used to compare existing names with a template.
    static func replacingForbiddenCharacters(in text: String) -> String {
        String(
            text.precomposedStringWithCanonicalMapping.map { character in
                isForbidden(character) ? replacement : character
            })
    }

    private static func isForbidden(_ character: Character) -> Bool {
        if "/\\:*?\"<>|".contains(character) { return true }
        return character.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }

    /// Splits off a short extension like `.dmg`; a name starting with a dot has none.
    private static func split(_ name: String) -> (stem: String, fileExtension: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return (name, "") }
        let fileExtension = name[dot...]
        guard fileExtension.count > 1, fileExtension.count <= 16 else { return (name, "") }
        return (String(name[..<dot]), String(fileExtension))
    }

    private static func truncated(stem: String, fileExtension: String, maximumBytes: Int) -> String {
        let budget = maximumBytes - fileExtension.utf8.count
        guard stem.utf8.count > budget else { return stem + fileExtension }
        var result = ""
        var bytes = 0
        for character in stem {
            let size = character.utf8.count
            guard bytes + size <= budget else { break }
            result.append(character)
            bytes += size
        }
        while let last = result.last, last == "." || last.isWhitespace {
            result.removeLast()
        }
        return (result.isEmpty ? fallbackName : result) + fileExtension
    }
}
