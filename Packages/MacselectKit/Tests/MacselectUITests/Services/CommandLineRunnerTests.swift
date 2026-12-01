import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

/// Captures what the tool writes.
nonisolated private final class CapturedOutput: CLIOutputWriting {
    private let streams = Mutex<(output: String, error: String)>(("", ""))

    var output: String { streams.withLock { $0.output } }
    var error: String { streams.withLock { $0.error } }

    func writeOutput(_ text: String) { streams.withLock { $0.output += text } }
    func writeError(_ text: String) { streams.withLock { $0.error += text } }
}

/// Hands out a fixed password and counts the reads.
nonisolated private final class FixedPassword: CLIPasswordReading {
    private let value: String?
    private let reads = Mutex(0)

    init(_ value: String?) { self.value = value }

    var readCount: Int { reads.withLock { $0 } }

    func readPassword() -> SecretData? {
        reads.withLock { $0 += 1 }
        return value.map(SecretData.init)
    }
}

@Suite("Command line: commands")
struct CommandLineRunnerTests {
    private let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    private func makeRunner(
        collections: [BackupCollection] = SampleCollections.all, records: [RunRecord] = [],
        resolver: any CollectionResolving = StubCollectionResolver(), executor: StubRunExecutor = StubRunExecutor(),
        password: String? = nil
    ) -> (CLICommandRunner, CapturedOutput, FixedPassword) {
        let output = CapturedOutput()
        let passwordReader = FixedPassword(password)
        let paths = AppPaths(
            root: URL(filePath: "/Test/macselect"), userHome: home, temporaryRoot: URL(filePath: "/Test/tmp"))
        let services = CLIServices(
            collections: InMemoryCollectionStore(collections: collections),
            history: InMemoryHistoryStore(records: records), resolver: resolver, runner: executor, paths: paths)
        let runner = CLICommandRunner(
            services: { services }, output: output, passwordReader: passwordReader,
            errorTexts: ErrorTexts(usesLocalizedTexts: true),
            renderer: CLITextRenderer(locale: Locale(identifier: "en_US"), timeZone: .gmt), version: "1.0")
        return (runner, output, passwordReader)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from text: String) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(text.utf8))
    }

    private func record(for collection: BackupCollection, outcome: RunOutcome, trigger: RunTrigger) -> RunRecord {
        RunRecord(
            id: RunID(), collectionID: collection.id, trigger: trigger, startedAt: Date(timeIntervalSince1970: 0),
            finishedAt: Date(timeIntervalSince1970: 60), outcome: outcome, fileCount: 3, totalBytes: 2048,
            destinations: [
                .init(destinationID: DestinationID(), outcome: .written(fileName: "Enpass_1970.dmg", bytes: 1024))
            ], issues: [], password: PasswordStamp(ref: .default, version: 1))
    }

    // MARK: Help and usage

    @Test func usageErrorsExitWith64() async {
        let (runner, output, _) = makeRunner()
        #expect(await runner.execute(arguments: ["bogus"]) == .usage)
        #expect(output.error.contains("“bogus” is not a macselect command."))
        #expect(output.output.isEmpty)
    }

    @Test func usageErrorsAsJSONGoToStandardOutput() async throws {
        let (runner, output, _) = makeRunner()
        #expect(await runner.execute(arguments: ["run", "--json"]) == .usage)
        let failure = try decode(CLIReport.Failure.self, from: output.output)
        #expect(failure.exitCode == 64)
        #expect(failure.error.hint?.contains("macselect list") == true)
    }

    @Test func helpAndVersionNeedNoServices() async {
        let output = CapturedOutput()
        let runner = CLICommandRunner(
            services: {
                Issue.record("services must not be built for help")
                return CLIServices(
                    collections: InMemoryCollectionStore(), history: InMemoryHistoryStore(),
                    resolver: StubCollectionResolver(), runner: StubRunExecutor(),
                    paths: AppPaths(
                        root: URL(filePath: "/x"), userHome: URL(filePath: "/x"), temporaryRoot: URL(filePath: "/x")))
            }, output: output, passwordReader: FixedPassword(nil), errorTexts: ErrorTexts(usesLocalizedTexts: false),
            version: "1.2")
        #expect(await runner.execute(arguments: ["--help"]) == .success)
        #expect(await runner.execute(arguments: ["--version"]) == .success)
        #expect(output.output.contains("macselect run <collection>"))
        #expect(output.output.contains("macselect 1.2"))
    }

    // MARK: list

    @Test func listShowsCollectionsSortedWithTheirLastRun() async throws {
        let enpass = SampleCollections.enpass
        let (runner, output, _) = makeRunner(records: [record(for: enpass, outcome: .succeeded, trigger: .schedule)])
        #expect(await runner.execute(arguments: ["list", "--json"]) == .success)
        let listing = try decode(CLIReport.Listing.self, from: output.output)
        #expect(listing.collections.map(\.name) == ["Dotfiles", "Enpass", "Large"])
        #expect(listing.collections[1].lastRun?.outcome == "succeeded")
        #expect(listing.collections[1].lastRun?.trigger == "schedule")
        #expect(listing.collections[0].lastRun == nil)
    }

    @Test func listAsTextIsReadable() async {
        let (runner, output, _) = makeRunner(collections: [])
        #expect(await runner.execute(arguments: ["list"]) == .success)
        #expect(output.output == "No collections yet. Create one in macselect.\n")
    }

    // MARK: preview

    @Test func previewWritesEntriesWithStatus() async throws {
        let enpass = SampleCollections.enpass
        let resolved = ResolvedCollection(
            collectionID: enpass.id, resolvedAt: Date(timeIntervalSince1970: 0),
            entries: [
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: home.appending(path: "Documents/Enpass/Backups/a.enpassbackup"),
                    targetPath: "a.enpassbackup", isDirectory: false, size: 1500, modificationDate: nil,
                    status: .stale(days: 40)),
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: home.appending(path: "gone.plist"), targetPath: "gone.plist",
                    isDirectory: false, size: 0, modificationDate: nil, status: .missing),
            ])
        let (runner, output, _) = makeRunner(resolver: StubCollectionResolver(result: resolved))
        #expect(await runner.execute(arguments: ["preview", "enpass", "--json"]) == .success)
        let preview = try decode(CLIReport.Preview.self, from: output.output)
        #expect(preview.collection.name == "Enpass")
        #expect(preview.fileCount == 1)
        #expect(preview.entries[0].status == "stale")
        #expect(preview.entries[0].staleDays == 40)
        #expect(preview.entries[0].sourcePath == "~/Documents/Enpass/Backups/a.enpassbackup")
        #expect(preview.entries[1].isIncluded == false)

        let (textRunner, textOutput, _) = makeRunner(resolver: StubCollectionResolver(result: resolved))
        #expect(await textRunner.execute(arguments: ["preview", "Enpass"]) == .success)
        #expect(textOutput.output.contains("outdated, 40 days old"))
        #expect(textOutput.output.contains("✗ gone.plist"))
    }

    @Test func previewOfAnUnknownCollectionExitsWith66() async {
        let (runner, output, _) = makeRunner()
        #expect(await runner.execute(arguments: ["preview", "Photos"]) == .collectionNotFound)
        #expect(output.error.contains("There is no collection called “Photos”."))
        #expect(output.error.contains("Dotfiles, Enpass, Large"))
    }

    @Test func previewErrorsUseTheDomainMessage() async {
        let (runner, output, _) = makeRunner(resolver: StubCollectionResolver(error: .invalidRule(reason: "bad")))
        #expect(await runner.execute(arguments: ["preview", "Enpass"]) == .failure)
        #expect(output.error.contains(String(localized: MacselectError.invalidRule(reason: "bad").message)))
    }

    // MARK: run

    @Test func runReportsSuccessAndStartsWithTheCommandLineTrigger() async throws {
        let enpass = SampleCollections.enpass
        let executor = StubRunExecutor(outcome: .succeeded)
        let (runner, output, passwords) = makeRunner(
            records: [record(for: enpass, outcome: .succeeded, trigger: .commandLine)], executor: executor)
        #expect(await runner.execute(arguments: ["run", "Enpass", "--json"]) == .success)
        let report = try decode(CLIReport.Run.self, from: output.output)
        #expect(report.outcome == "succeeded")
        #expect(report.exitCode == 0)
        #expect(report.destinations.first?.fileName == "Enpass_1970.dmg")
        #expect(executor.receivedRequests.map(\.trigger) == [.commandLine])
        #expect(passwords.readCount == 0)
        #expect(output.error.isEmpty, "JSON mode writes no progress")
    }

    @Test func runShowsProgressUnlessQuiet() async {
        let (runner, output, _) = makeRunner()
        #expect(await runner.execute(arguments: ["run", "Enpass"]) == .success)
        #expect(output.error.contains("Collecting files…"))
        #expect(output.error.contains("Verifying…"))
        #expect(output.output.contains("Enpass: backed up"))

        let (quietRunner, quietOutput, _) = makeRunner()
        #expect(await quietRunner.execute(arguments: ["run", "-q", "Enpass"]) == .success)
        #expect(quietOutput.error.isEmpty)
    }

    @Test(arguments: [
        (RunOutcome.succeededWithWarnings, CLIExitCode.completedWithWarnings),
        (.failed(.passwordIncorrect), .failure),
        (.failed(.destinationUnreachable(name: "NAS")), .temporaryFailure),
        (.cancelled, .cancelled),
    ])
    func runExitCodeFollowsTheOutcome(outcome: RunOutcome, expected: CLIExitCode) async {
        let (runner, _, _) = makeRunner(executor: StubRunExecutor(outcome: outcome))
        #expect(await runner.execute(arguments: ["run", "Enpass", "-q"]) == expected)
    }

    @Test func failedRunsExplainWhatToDo() async throws {
        let (runner, output, _) = makeRunner(executor: StubRunExecutor(outcome: .failed(.passwordIncorrect)))
        #expect(await runner.execute(arguments: ["run", "Enpass", "--json"]) == .failure)
        let report = try decode(CLIReport.Run.self, from: output.output)
        #expect(report.error?.message == String(localized: MacselectError.passwordIncorrect.message))
        #expect(report.error?.hint != nil)
        #expect(report.destinations.isEmpty, "a record of another run is not reported")
    }

    @Test func passwordPerRunCollectionsNeedPasswordStdin() async {
        var collection = BackupCollection(name: "Secret", destinations: SampleCollections.enpass.destinations)
        collection.action.askPasswordEachRun = true
        let executor = StubRunExecutor()
        let (runner, output, _) = makeRunner(collections: [collection], executor: executor)
        #expect(await runner.execute(arguments: ["run", "Secret"]) == .failure)
        #expect(output.error.contains("--password-stdin"))
        #expect(executor.receivedRequests.isEmpty)

        let (withPassword, _, passwords) = makeRunner(collections: [collection], executor: executor, password: "pw")
        #expect(await withPassword.execute(arguments: ["run", "Secret", "--password-stdin", "-q"]) == .success)
        #expect(passwords.readCount == 1)
        #expect(executor.receivedRequests.count == 1)
    }

    @Test func passwordStdinWithoutAPasswordIsAUsageError() async {
        let executor = StubRunExecutor()
        let (runner, output, passwords) = makeRunner(executor: executor)
        #expect(await runner.execute(arguments: ["run", "Enpass", "--password-stdin"]) == .usage)
        #expect(passwords.readCount == 1)
        #expect(output.error.contains("standard input"))
        #expect(executor.receivedRequests.isEmpty, "no run without the password the user meant to pass")
    }

    @Test func interruptionOutsideARunEndsTheToolAtOnce() async {
        let interruption = CLIRunInterruption()
        #expect(await interruption.interrupt(), "list and preview have nothing to clean up")
        await interruption.prepareForRun()
        #expect(await interruption.interrupt() == false, "a run is cancelled and cleaned up instead")
    }

    @Test func interruptionCancelsTheActiveRunAndWaitsForItsOutcome() async {
        let executor = StubRunExecutor(stepDelay: .milliseconds(50))
        let interruption = CLIRunInterruption()
        let output = CapturedOutput()
        let services = CLIServices(
            collections: InMemoryCollectionStore(collections: SampleCollections.all),
            history: InMemoryHistoryStore(), resolver: StubCollectionResolver(), runner: executor,
            paths: AppPaths(root: URL(filePath: "/x"), userHome: home, temporaryRoot: URL(filePath: "/x")))
        let runner = CLICommandRunner(
            services: { services }, output: output, passwordReader: FixedPassword(nil), interruption: interruption,
            errorTexts: ErrorTexts(usesLocalizedTexts: true), version: "1.0")
        let command = Task { await runner.execute(arguments: ["run", "Enpass", "-q"]) }
        try? await Task.sleep(for: .milliseconds(60))
        await interruption.interrupt()
        #expect(await command.value == .cancelled)
        #expect(await interruption.wasInterrupted)
    }
}
