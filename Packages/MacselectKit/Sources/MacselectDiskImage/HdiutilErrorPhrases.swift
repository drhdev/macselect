import Darwin
import Foundation

/// The texts `hdiutil` uses for the POSIX errors the mapping recognizes.
///
/// hdiutil localizes its error texts in the user's language and ignores `LANG`/`LC_ALL` (decision E32): on a
/// German system a wrong passphrase reads `hdiutil: verify failed - Authentifizierungsfehler`. Each list holds
/// the English and German texts plus the text Foundation gives for the same POSIX error in the current
/// language. Matching ignores case.
struct HdiutilErrorPhrases: Sendable, Equatable {
    /// `EAUTH`, used for a wrong passphrase.
    var authenticationError: [String]
    /// `ENOSPC`.
    var noSpaceLeft: [String]
    /// `EEXIST`.
    var fileExists: [String]
    /// `ENOENT`.
    var noSuchFile: [String]

    /// Creates phrase lists; empty texts are dropped because they would match every message.
    init(authenticationError: [String], noSpaceLeft: [String], fileExists: [String], noSuchFile: [String]) {
        self.authenticationError = Self.cleaned(authenticationError)
        self.noSpaceLeft = Self.cleaned(noSpaceLeft)
        self.fileExists = Self.cleaned(fileExists)
        self.noSuchFile = Self.cleaned(noSuchFile)
    }

    /// The English texts only.
    static let english = HdiutilErrorPhrases(
        authenticationError: ["Authentication error"], noSpaceLeft: ["No space left on device"],
        fileExists: ["File exists"], noSuchFile: ["No such file or directory"])

    /// The German texts hdiutil prints (macOS 27, observed in T1). macselect ships English and German, and
    /// Foundation only localizes for a process whose bundle declares the language; the command-line tool and the
    /// test runner declare none and would get English only (decision E32).
    static let german = HdiutilErrorPhrases(
        authenticationError: ["Authentifizierungsfehler"], noSpaceLeft: ["Auf dem Gerät ist kein Platz verfügbar"],
        fileExists: ["Datei existiert"], noSuchFile: ["Es existiert keine Datei und kein Ordner dieser Art"])

    /// English, German and the current language, computed once per process.
    static let current = english.adding(
        authenticationError: german.authenticationError, noSpaceLeft: german.noSpaceLeft,
        fileExists: german.fileExists, noSuchFile: german.noSuchFile
    ).adding(
        authenticationError: localizedTexts(of: EAUTH), noSpaceLeft: localizedTexts(of: ENOSPC),
        fileExists: localizedTexts(of: EEXIST), noSuchFile: localizedTexts(of: ENOENT))

    /// The phrase lists extended by further texts, for example those of another language.
    func adding(authenticationError: [String], noSpaceLeft: [String], fileExists: [String], noSuchFile: [String])
        -> HdiutilErrorPhrases
    {
        HdiutilErrorPhrases(
            authenticationError: self.authenticationError + authenticationError,
            noSpaceLeft: self.noSpaceLeft + noSpaceLeft, fileExists: self.fileExists + fileExists,
            noSuchFile: self.noSuchFile + noSuchFile)
    }

    /// Whether `message` contains one of `phrases`, ignoring case.
    static func message(_ message: String, containsAnyOf phrases: [String]) -> Bool {
        phrases.contains { message.range(of: $0, options: [.caseInsensitive]) != nil }
    }

    /// Foundation's texts for a POSIX error in the current language.
    ///
    /// `localizedFailureReason` is the bare text hdiutil prints (`Authentifizierungsfehler`);
    /// `localizedDescription` adds a sentence in front of it and is kept as well.
    static func localizedTexts(of code: Int32) -> [String] {
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        return [error.localizedFailureReason, error.localizedDescription].compactMap(\.self)
    }

    // MARK: Helpers

    private static func cleaned(_ phrases: [String]) -> [String] {
        var seen = Set<String>()
        return
            phrases
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}
