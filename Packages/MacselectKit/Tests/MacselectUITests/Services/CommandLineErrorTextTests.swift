import Foundation
import MacselectModel
import Testing

/// The tool's error texts (E16): found through the enclosing app bundle, in the user's language, and always
/// equal to the model's own texts.
@Suite("Command line: error texts")
struct CommandLineErrorTextTests {
    /// One error per `MacselectError` case.
    static let everyCase: [MacselectError] = [
        .sourceMissing(path: "~/a.txt"), .accessDenied(path: "~/b"), .fullDiskAccessRequired(path: "~/Mail"),
        .systemProtected(path: "/System"), .invalidRule(reason: "bad pattern"), .invalidTreeEdit(reason: "loop"),
        .invalidFileNameTemplate(reason: "empty"), .destinationUnreachable(name: "NAS"),
        .volumeNotFound(name: "Stick"), .networkMountFailed(url: "smb://nas/backup", detail: "x"),
        .insufficientSpace(volume: "Stick", missingBytes: 1_500_000_000),
        .fileTooLargeForFileSystem(fileName: "big.dmg", fileSystem: "FAT32"), .passwordMissing, .passwordIncorrect,
        .keychainFailed(status: -25300), .diskImageFailed(operation: "attach", detail: "x"),
        .verificationFailed(fileName: "a.dmg"), .checksumMismatch(fileName: "b.dmg"),
        .collectionFileCorrupt(fileName: "c.macselect"), .settingsFileCorrupt(fileName: "settings.json"),
        .unsupportedSchemaVersion(7), .writeFailed(path: "~/w", detail: "x"), .readFailed(path: "~/r", detail: "x"),
        .processFailed(executable: "hdiutil", exitCode: 35, detail: "x"), .helperNotInstalled,
        .helperRejected(path: "/etc/hosts"), .loginItemFailed(detail: "x"), .alreadyRunning(collectionName: "Enpass"),
        .noDestinations(collectionName: "Enpass"), .cancelled,
    ]

    /// The model's resource bundle as the test process sees it (here `Bundle.module` works).
    private static var modelBundleURL: URL? {
        if case .atURL(let url) = MacselectError.cancelled.message.bundle { return url }
        return nil
    }

    private static func modelText(_ resource: LocalizedStringResource, language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    private func table(_ language: String) throws -> ErrorTextTable {
        let url = try #require(Self.modelBundleURL)
        let table = try #require(ErrorTextTable.load(bundleURL: url, preferredLanguages: [language], locale: .current))
        #expect(table.language == language)
        return table
    }

    // MARK: Same texts as the model

    @Test(arguments: ["en", "de"])
    func catalogTextsMatchTheModel(language: String) throws {
        let texts = ErrorTexts(table: try table(language))
        for error in Self.everyCase {
            #expect(texts.message(for: error) == Self.modelText(error.message, language: language), "\(error)")
            #expect(texts.hint(for: error) == error.recovery.map { Self.modelText($0, language: language) }, "\(error)")
        }
    }

    @Test func everyKeyIsInTheGermanTable() throws {
        let german = try table("de")
        for error in Self.everyCase {
            #expect(german.formats[ErrorTextSpec.message(for: error).key] != nil, "\(error)")
            if let hint = ErrorTextSpec.hint(for: error) { #expect(german.formats[hint.key] != nil, "\(error)") }
        }
    }

    @Test func englishFallbackMatchesTheEnglishCatalog() throws {
        let catalog = ErrorTexts(table: ErrorTextTable(language: "en", locale: Locale(identifier: "en"), formats: [:]))
        let english = ErrorTexts(table: try table("en"))
        for error in Self.everyCase where error != .insufficientSpace(volume: "Stick", missingBytes: 1_500_000_000) {
            #expect(ErrorTexts.english.message(for: error) == english.message(for: error), "\(error)")
            #expect(ErrorTexts.english.hint(for: error) == english.hint(for: error), "\(error)")
            #expect(catalog.message(for: error) == ErrorTexts.english.message(for: error))
        }
    }

    @Test func germanTextsWithArguments() throws {
        let german = ErrorTexts(table: try table("de"))
        #expect(german.message(for: .sourceMissing(path: "~/x")) == "„~/x“ wurde nicht gefunden.")
        #expect(
            german.message(for: .fileTooLargeForFileSystem(fileName: "a.dmg", fileSystem: "FAT32"))
                == "„a.dmg“ ist zu groß für ein Laufwerk mit FAT32.")
        #expect(german.hint(for: .passwordMissing) == "Lege das Passwort in den Einstellungen neu fest.")
        #expect(german.hint(for: .cancelled) == nil)
    }

    @Test func sizesUseTheLocale() {
        let error = MacselectError.insufficientSpace(volume: "Stick", missingBytes: 1_500_000_000)
        let german = ErrorTextTable(language: "de", locale: Locale(identifier: "de_DE"), formats: [:])
        let germanSize = german.text(for: ErrorTextSpec.message(for: error))
        #expect(germanSize.hasPrefix("1,5"))
        #expect(germanSize.hasSuffix("more space is needed on “Stick”."))
        #expect(ErrorTexts.english.message(for: error).hasPrefix("1.5"))
    }

    // MARK: Finding the bundle

    @Test func preferredLanguageWinsAndUnknownFallsBackToEnglish() throws {
        let url = try #require(Self.modelBundleURL)
        let german = ErrorTextTable.load(bundleURL: url, preferredLanguages: ["de-DE", "en"], locale: .current)
        #expect(german?.language == "de")
        let other = ErrorTextTable.load(bundleURL: url, preferredLanguages: ["ja"], locale: .current)
        #expect(other?.language == "en")
        #expect(
            ErrorTextTable.load(
                bundleURL: URL(filePath: "/nowhere.bundle"), preferredLanguages: ["de"], locale: .current) == nil)
    }

    @Test func toolInsideTheAppLooksInTheAppResourcesFirst() {
        let candidates = ErrorTexts.candidateBundleURLs(
            executableURL: URL(filePath: "/Applications/macselect.app/Contents/Helpers/macselect"),
            mainResourceURL: nil)
        #expect(
            candidates.map { $0.path(percentEncoded: false) } == [
                "/Applications/macselect.app/Contents/Resources/MacselectKit_MacselectModel.bundle/",
                "/Applications/macselect.app/Contents/Helpers/MacselectKit_MacselectModel.bundle/",
            ])
    }

    @Test func duplicateCandidatesAreDropped() {
        let candidates = ErrorTexts.candidateBundleURLs(
            executableURL: URL(filePath: "/tool/bin/macselect"), mainResourceURL: URL(filePath: "/tool/bin"))
        #expect(candidates.count == 2)
    }

    @Test func detectTakesTheFirstLoadableBundle() {
        var asked: [String] = []
        let found = ErrorTexts.detect(
            candidates: [URL(filePath: "/a.bundle"), URL(filePath: "/b.bundle"), URL(filePath: "/c.bundle")],
            preferredLanguages: ["de"], locale: Locale(identifier: "de_DE"),
            loadTable: { url, languages, locale in
                asked.append(url.path(percentEncoded: false))
                guard url.lastPathComponent == "b.bundle" else { return nil }
                return ErrorTextTable(
                    language: languages[0], locale: locale, formats: ["error.passwordMissing": "Kein Passwort."])
            })
        #expect(asked == ["/a.bundle", "/b.bundle"])
        #expect(found.usesCatalog)
        #expect(found.message(for: .passwordMissing) == "Kein Passwort.")
        // A key missing from the table falls back to English instead of showing the key.
        #expect(found.message(for: .passwordIncorrect) == "The password is incorrect.")
    }

    @Test func withoutBundleTheTextsAreEnglish() {
        let missing = ErrorTexts.detect(candidates: [URL(filePath: "/nowhere.bundle")])
        #expect(!missing.usesCatalog)
        #expect(missing.message(for: .sourceMissing(path: "~/x")) == "“~/x” was not found.")
        #expect(
            missing.hint(for: .sourceMissing(path: "~/x")) == "Check whether the file was moved, and reassign it.")
    }
}
