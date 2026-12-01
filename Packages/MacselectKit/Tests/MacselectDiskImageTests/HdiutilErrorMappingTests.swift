import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDiskImage

@Suite("hdiutil error mapping")
struct HdiutilErrorMappingTests {
    static let image = URL(filePath: "/tmp/macselect-test/Keys.dmg")

    private func failing(_ verb: String, message: String, exitCode: Int32 = 1) async -> RecordingProcessRunner {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: verb, exitCode: exitCode, error: message)
        return runner
    }

    @Test func authenticationErrorMeansWrongPassword() async throws {
        let runner = await failing("attach", message: "hdiutil: attach failed - Authentication error")
        try await TestDirectory.with { directory in
            let service = HdiutilDiskImageService(runner: runner, mountRoot: directory)
            await #expect(throws: MacselectError.passwordIncorrect) {
                _ = try await service.attach(Self.image, password: SecretData("wrong"))
            }
        }
    }

    @Test func verifyFailureNamesTheFile() async throws {
        let runner = await failing("verify", message: "hdiutil: verify failed - checksum of image is invalid")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(throws: MacselectError.verificationFailed(fileName: "Keys.dmg")) {
            try await service.verify(Self.image, password: SecretData("pw"))
        }
    }

    @Test func missingImageIsReportedAsMissingSource() async throws {
        let runner = await failing("compact", message: "hdiutil: compact failed - No such file or directory")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(throws: MacselectError.sourceMissing(path: "/tmp/macselect-test/Keys.dmg")) {
            try await service.compact(Self.image, password: SecretData("pw"))
        }
    }

    @Test func existingDestinationIsAWriteFailure() async throws {
        try await TestDirectory.with { directory in
            let runner = await failing("create", message: "hdiutil: create failed - File exists")
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            let service = HdiutilDiskImageService(runner: runner, mountRoot: directory)
            let request = ConvertImageRequest(
                source: URL(filePath: "/tmp/a.sparseimage"), destination: Self.image, format: .compressed)
            await #expect(
                throws: MacselectError.writeFailed(
                    path: "/tmp/macselect-test/Keys.dmg", detail: "hdiutil: create failed - File exists (exit code 1)")
            ) {
                _ = try await service.convert(request, password: SecretData("pw"))
            }
        }
    }

    @Test func deprecationNoticesAreNotPartOfTheDetail() {
        let result = ProcessResult(
            exitCode: 1, standardOutput: Data(),
            standardError: Data(
                """
                hdiutil: convert -format is deprecated. Use diskutil image create from instead.
                hdiutil: convert failed - Authentication error
                """.utf8))
        #expect(
            HdiutilErrorMapping.detailText(result) == "hdiutil: convert failed - Authentication error (exit code 1)")
    }

    @Test func deprecationNoticeOnStandardErrorDoesNotFailASuccessfulCall() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(
            toVerb: "info", output: HdiutilFixtures.infoOutput,
            error: "WARNING: hdiutil is deprecated. Use diskutil image instead.")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        #expect(try await service.attachedImages().count == 1)
    }

    @Test func textBeforeThePropertyListIsIgnored() throws {
        let data = Data(("hdiutil: verb is deprecated\n" + HdiutilFixtures.createOutput).utf8)
        #expect(
            try HdiutilPropertyList.createdPaths(data, operation: "create")
                == [URL(filePath: "/tmp/macselect-test/run.sparseimage")])
    }

    @Test func otherFailuresKeepTheDetail() async throws {
        let runner = await failing(
            "detach", message: "hdiutil: couldn't unmount \"disk7\" - Resource busy", exitCode: 16)
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        let mounted = MountedImage(imageURL: Self.image, mountPoint: URL(filePath: "/tmp/m"), devicePath: "/dev/disk7")
        await #expect(
            throws: MacselectError.diskImageFailed(
                operation: "detach", detail: "hdiutil: couldn't unmount \"disk7\" - Resource busy (exit code 16)")
        ) {
            try await service.detach(mounted, force: false)
        }
    }

    @Test func unreadableOutputIsReported() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "info", output: "not a plist")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(
            throws: MacselectError.diskImageFailed(operation: "info", detail: "Unreadable property list output.")
        ) {
            _ = try await service.attachedImages()
        }
    }

    @Test func detailFallsBackToOutputAndExitCode() {
        let empty = ProcessResult(exitCode: 5, standardOutput: Data(), standardError: Data())
        #expect(HdiutilErrorMapping.detailText(empty) == "exit code 5")
        let outputOnly = ProcessResult(exitCode: 1, standardOutput: Data(" failed \n".utf8), standardError: Data())
        #expect(HdiutilErrorMapping.detailText(outputOnly) == "failed (exit code 1)")
        let long = ProcessResult(
            exitCode: 1, standardOutput: Data(), standardError: Data(String(repeating: "x", count: 900).utf8))
        #expect(HdiutilErrorMapping.detailText(long).count < 600)
    }

    // MARK: Localized messages (decision E32)

    /// The German texts Foundation gives for EAUTH, ENOSPC, EEXIST and ENOENT, as hdiutil prints them.
    static let german = HdiutilErrorPhrases.english.adding(
        authenticationError: ["Authentifizierungsfehler"], noSpaceLeft: ["Auf dem Gerät ist kein Platz verfügbar"],
        fileExists: ["Datei existiert"], noSuchFile: ["Es existiert keine Datei und kein Ordner dieser Art"])

    private func mapped(
        _ message: String, _ operation: HdiutilErrorMapping.Operation, phrases: HdiutilErrorPhrases = german
    ) -> MacselectError {
        let result = ProcessResult(exitCode: 1, standardOutput: Data(), standardError: Data(message.utf8))
        return HdiutilErrorMapping.error(for: result, operation: operation, image: Self.image, phrases: phrases)
    }

    @Test(arguments: [HdiutilErrorMapping.Operation.verify, .attach])
    func observedGermanAuthenticationErrorMeansWrongPassword(operation: HdiutilErrorMapping.Operation) {
        let message = "hdiutil: \(operation.rawValue) failed - Authentifizierungsfehler"
        #expect(mapped(message, operation) == .passwordIncorrect)
        #expect(mapped(message.uppercased(), operation) == .passwordIncorrect)
    }

    @Test func germanTextsMapLikeTheirEnglishCounterparts() {
        let pairs: [(english: String, german: String, operation: HdiutilErrorMapping.Operation)] = [
            ("No space left on device", "Auf dem Gerät ist kein Platz verfügbar", .verify),
            ("File exists", "Datei existiert", .create),
            ("File exists", "Datei existiert", .convert),
            ("No such file or directory", "Es existiert keine Datei und kein Ordner dieser Art", .create),
            ("No such file or directory", "Es existiert keine Datei und kein Ordner dieser Art", .attach),
            ("No such file or directory", "Es existiert keine Datei und kein Ordner dieser Art", .compact),
        ]
        for pair in pairs {
            let verb = pair.operation.rawValue
            let english = mapped("hdiutil: \(verb) failed - \(pair.english)", pair.operation)
            let german = mapped("hdiutil: \(verb) failed - \(pair.german)", pair.operation)
            #expect(Self.kind(of: german) == Self.kind(of: english), "\(pair.german) for \(verb)")
            #expect(Self.kind(of: german) != "verificationFailed" && Self.kind(of: german) != "other")
        }
        #expect(
            mapped("hdiutil: compact failed - Es existiert keine Datei und kein Ordner dieser Art", .compact)
                == .sourceMissing(path: "/tmp/macselect-test/Keys.dmg"))
    }

    @Test func englishTextsStillWork() {
        #expect(
            mapped("hdiutil: attach failed - Authentication error", .attach, phrases: .english) == .passwordIncorrect)
        #expect(
            mapped("hdiutil: attach failed - incorrect passphrase", .attach, phrases: .english) == .passwordIncorrect)
        #expect(
            mapped("hdiutil: verify failed - authentication error", .verify, phrases: .current) == .passwordIncorrect)
        #expect(
            mapped("hdiutil: attach failed - No such file or directory", .attach, phrases: .current)
                == .sourceMissing(path: "/tmp/macselect-test/Keys.dmg"))
        guard case .writeFailed = mapped("hdiutil: create failed - File exists", .create, phrases: .current) else {
            Issue.record("File exists was not a write failure")
            return
        }
    }

    @Test func germanTextIsNotRecognizedWithoutTheGermanPhrases() {
        #expect(
            mapped("hdiutil: verify failed - Authentifizierungsfehler", .verify, phrases: .english)
                == .verificationFailed(fileName: "Keys.dmg"))
    }

    /// The command-line tool and the test runner declare no German localization, so Foundation gives them English
    /// texts only; the built-in German table still recognizes what hdiutil prints on a German system.
    @Test func currentPhrasesRecognizeGermanWhateverTheProcessLanguage() {
        #expect(
            mapped("hdiutil: verify failed - Authentifizierungsfehler", .verify, phrases: .current)
                == .passwordIncorrect)
        #expect(HdiutilErrorPhrases.current.noSuchFile.contains(Self.german.noSuchFile[1]))
        #expect(HdiutilErrorPhrases.german.authenticationError == ["Authentifizierungsfehler"])
    }

    @Test func currentPhrasesContainFoundationsTextsForTheSameErrors() {
        let authentication = NSError(domain: NSPOSIXErrorDomain, code: Int(EAUTH))
        let current = HdiutilErrorPhrases.current
        #expect(current.authenticationError.contains(authentication.localizedDescription))
        if let reason = authentication.localizedFailureReason {
            #expect(current.authenticationError.contains(reason))
        }
        #expect(current.authenticationError.contains("Authentication error"))
        #expect(current.noSpaceLeft.contains("No space left on device"))
        #expect(current.fileExists.contains("File exists"))
        #expect(current.noSuchFile.contains("No such file or directory"))
    }

    @Test func emptyPhrasesNeverMatch() {
        let phrases = HdiutilErrorPhrases(
            authenticationError: ["", "  "], noSpaceLeft: [], fileExists: [], noSuchFile: [])
        #expect(phrases.authenticationError.isEmpty)
        #expect(mapped("hdiutil: verify failed - something else", .verify, phrases: phrases) != .passwordIncorrect)
    }

    private static func kind(of error: MacselectError) -> String {
        switch error {
        case .passwordIncorrect: "passwordIncorrect"
        case .writeFailed: "writeFailed"
        case .sourceMissing: "sourceMissing"
        case .verificationFailed: "verificationFailed"
        case .diskImageFailed: "diskImageFailed"
        default: "other"
        }
    }

    @Test func wholeDiskDetection() {
        #expect(HdiutilPropertyList.isWholeDisk("/dev/disk7"))
        #expect(HdiutilPropertyList.isWholeDisk("/dev/disk12"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/disk7s1"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/disk"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/rdisk7"))
    }
}
