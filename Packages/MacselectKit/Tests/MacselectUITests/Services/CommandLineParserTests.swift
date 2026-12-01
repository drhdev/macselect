import Foundation
import MacselectModel
import MacselectPorts
import Testing

/// Tests of the CLI's argument parsing, exit codes, lookup and error texts. The CLI sources come from
/// `CLI/Core/` through the `CommandLineCore` link, because the Xcode tool target has no test target.
@Suite("Command line: parsing")
struct CommandLineParserTests {
    @Test func parsesTheThreeCommands() throws {
        #expect(try CLIParser.parse(["list"]) == CLIInvocation(command: .list))
        #expect(try CLIParser.parse(["preview", "Enpass"]) == CLIInvocation(command: .preview(collection: "Enpass")))
        #expect(
            try CLIParser.parse(["run", "Passwords & Keys"])
                == CLIInvocation(command: .run(collection: "Passwords & Keys", readsPasswordFromStandardInput: false)))
    }

    @Test func acceptsOptionsAnywhere() throws {
        let invocation = try CLIParser.parse(["--json", "run", "-q", "Enpass", "--password-stdin"])
        #expect(invocation.command == .run(collection: "Enpass", readsPasswordFromStandardInput: true))
        #expect(invocation.format == .json)
        #expect(invocation.isQuiet)
    }

    @Test func doubleDashEndsOptions() throws {
        #expect(try CLIParser.parse(["preview", "--", "--json"]).command == .preview(collection: "--json"))
        #expect(try CLIParser.parse(["preview", "--", "--json"]).format == .text)
    }

    @Test func helpAndVersion() throws {
        #expect(try CLIParser.parse(["--help"]).command == .help)
        #expect(try CLIParser.parse(["run", "-h"]).command == .help)
        #expect(try CLIParser.parse(["help"]).command == .help)
        #expect(try CLIParser.parse(["--version"]).command == .version)
        #expect(try CLIParser.parse(["version"]).command == .version)
    }

    @Test(arguments: [
        ([], CLIUsageError.missingCommand),
        (["backup"], .unknownCommand("backup")),
        (["list", "--verbose"], .unknownOption("--verbose")),
        (["run"], .missingCollection(command: "run")),
        (["preview", "  "], .missingCollection(command: "preview")),
        (["run", "Passwords", "&", "Keys"], .unexpectedArgument("&")),
        (["list", "Enpass"], .unexpectedArgument("Enpass")),
        (["preview", "Enpass", "--password-stdin"], .optionNotAllowed(option: "--password-stdin", command: "preview")),
    ])
    func rejectsWrongCommandLines(arguments: [String], expected: CLIUsageError) {
        #expect(throws: expected) { try CLIParser.parse(arguments) }
        #expect(!expected.message.isEmpty)
        #expect(!expected.hint.isEmpty)
    }

    @Test func usageDocumentsEveryExitCode() {
        for code in CLIExitCode.allCases {
            #expect(CLIParser.usage.contains("  \(code.rawValue) "), "exit code \(code.rawValue) is not documented")
        }
    }
}

@Suite("Command line: exit codes, lookup, texts")
struct CommandLineSupportTests {
    @Test func exitCodesFollowTheOutcome() {
        #expect(CLIExitCode.forOutcome(.succeeded) == .success)
        #expect(CLIExitCode.forOutcome(.succeededWithWarnings) == .completedWithWarnings)
        #expect(CLIExitCode.forOutcome(.cancelled) == .cancelled)
        #expect(CLIExitCode.forOutcome(.failed(.passwordIncorrect)) == .failure)
        #expect(CLIExitCode.forOutcome(.failed(.volumeNotFound(name: "KEY-01"))) == .temporaryFailure)
        #expect(CLIExitCode.forError(.alreadyRunning(collectionName: "Enpass")) == .temporaryFailure)
        #expect(CLIExitCode.forError(.cancelled) == .cancelled)
    }

    private let collections = [
        BackupCollection(name: "Passwords & Keys"),
        BackupCollection(name: "Dotfiles"),
        BackupCollection(name: "dotfiles"),
        BackupCollection(name: "Café"),
    ]

    @Test func findsByIDExactNameAndLooseName() throws {
        #expect(try CollectionLookup.find(collections[0].id.description, in: collections) == collections[0])
        #expect(try CollectionLookup.find("Passwords & Keys", in: collections) == collections[0])
        #expect(try CollectionLookup.find(" passwords & keys ", in: collections) == collections[0])
        #expect(try CollectionLookup.find("cafe", in: collections) == collections[3])
        // An exact match wins over case-insensitive matches.
        #expect(try CollectionLookup.find("dotfiles", in: collections) == collections[2])
    }

    @Test func reportsMissingAndAmbiguousCollections() {
        #expect(throws: CollectionLookupError.self) { try CollectionLookup.find("DOTFILES", in: collections) }
        do {
            _ = try CollectionLookup.find("Photos", in: collections)
            Issue.record("expected an error")
        } catch {
            #expect(error.hint.contains("Dotfiles"))
        }
        #expect(throws: CollectionLookupError.notFound(selector: "x", available: [])) {
            try CollectionLookup.find("x", in: [])
        }
    }

    @Test func errorTextsWithoutTheModelBundleNeverTouchTheCatalog() {
        let missing = ErrorTexts.detect(
            searchDirectories: [URL(filePath: "/Applications/macselect.app/Contents/Helpers"), nil],
            bundleExists: { _ in false })
        #expect(!missing.usesLocalizedTexts)
        #expect(missing.message(for: .sourceMissing(path: "~/x")).contains("sourceMissing"))
        #expect(missing.hint(for: .sourceMissing(path: "~/x"))?.contains("install macselect again") == true)
    }

    @Test func errorTextsLookWhereTheBundleAccessorLooks() {
        var checked: [String] = []
        let found = ErrorTexts.detect(
            searchDirectories: [nil, URL(filePath: "/tool/Resources"), URL(filePath: "/tool")],
            bundleExists: { url in
                checked.append(url.path(percentEncoded: false))
                return url.path(percentEncoded: false).hasPrefix("/tool/MacselectKit_MacselectModel.bundle")
            })
        #expect(found.usesLocalizedTexts)
        #expect(checked.first == "/tool/Resources/MacselectKit_MacselectModel.bundle/")
        #expect(found.message(for: .passwordMissing) == String(localized: MacselectError.passwordMissing.message))
    }

    @Test func passwordLineStopsAtTheLineBreak() {
        let secret = CLIPasswordInput.secret(from: Array("s3cret\r\nnext".utf8))
        #expect(secret?.matches(SecretData("s3cret")) == true)
        #expect(CLIPasswordInput.secret(from: Array("\n".utf8)) == nil)
        #expect(CLIPasswordInput.secret(from: []) == nil)
    }
}
