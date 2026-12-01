import Foundation
import MacselectModel
import MacselectPorts

/// Executes a parsed command against the ports and writes the result. Returns the exit code instead of
/// exiting, so tests can drive it with fakes.
nonisolated struct CLICommandRunner: Sendable {
    /// Builds the ports on first use, so `help` and usage errors touch no adapter.
    var makeServices: @Sendable () -> CLIServices
    var output: any CLIOutputWriting
    var passwordReader: any CLIPasswordReading
    var interruption: CLIRunInterruption
    var errorTexts: ErrorTexts
    var renderer: CLITextRenderer
    var encoder: CLIJSONEncoder
    /// Version shown by `--version`.
    var version: String

    init(
        services makeServices: @escaping @Sendable () -> CLIServices, output: any CLIOutputWriting,
        passwordReader: any CLIPasswordReading,
        interruption: CLIRunInterruption = CLIRunInterruption(), errorTexts: ErrorTexts,
        renderer: CLITextRenderer = CLITextRenderer(), encoder: CLIJSONEncoder = CLIJSONEncoder(), version: String
    ) {
        self.makeServices = makeServices
        self.output = output
        self.passwordReader = passwordReader
        self.interruption = interruption
        self.errorTexts = errorTexts
        self.renderer = renderer
        self.encoder = encoder
        self.version = version
    }

    /// Parses and executes `arguments` (without the program name).
    func execute(arguments: [String]) async -> CLIExitCode {
        let invocation: CLIInvocation
        do {
            invocation = try CLIParser.parse(arguments)
        } catch {
            let wantsJSON = arguments.contains("--json")
            report(CLIReport.Problem(message: error.message, hint: error.hint), exitCode: .usage, json: wantsJSON)
            return .usage
        }
        return await execute(invocation)
    }

    /// Executes a parsed command.
    func execute(_ invocation: CLIInvocation) async -> CLIExitCode {
        let json = invocation.format == .json
        switch invocation.command {
        case .help:
            output.writeOutput(CLIParser.usage)
            return .success
        case .version:
            output.writeOutput(json ? encoder.encode(["version": version]) : "macselect \(version)\n")
            return .success
        case .list:
            return await list(services: makeServices(), json: json)
        case .preview(let selector):
            return await preview(selector, services: makeServices(), json: json)
        case .run(let selector, let readsPassword):
            return await run(
                selector, readsPassword: readsPassword, services: makeServices(), json: json,
                quiet: invocation.isQuiet)
        }
    }

    // MARK: list

    private func list(services: CLIServices, json: Bool) async -> CLIExitCode {
        let loaded = await services.collections.loadAll()
        var summaries: [CLIReport.CollectionSummary] = []
        for collection in loaded.collections.sorted(by: Self.byName) {
            let last = try? await services.history.records(for: collection.id, limit: 1).first
            summaries.append(CLIReport.collection(collection, lastRecord: last))
        }
        let listing = CLIReport.Listing(collections: summaries, problems: loaded.failures.map(problem(for:)))
        output.writeOutput(json ? encoder.encode(listing) : renderer.listing(listing))
        return .success
    }

    // MARK: preview

    private func preview(_ selector: String, services: CLIServices, json: Bool) async -> CLIExitCode {
        guard let collection = await findCollection(selector, in: services, json: json) else {
            return .collectionNotFound
        }
        do {
            let resolved = try await services.resolver.resolve(collection)
            let report = CLIReport.preview(resolved, of: collection, home: services.paths.userHome)
            output.writeOutput(json ? encoder.encode(report) : renderer.preview(report))
            return .success
        } catch {
            let exitCode = CLIExitCode.forError(error)
            report(problem(for: error), exitCode: exitCode, json: json)
            return exitCode
        }
    }

    // MARK: run

    private func run(
        _ selector: String, readsPassword: Bool, services: CLIServices, json: Bool, quiet: Bool
    ) async -> CLIExitCode {
        await interruption.prepareForRun()
        guard let collection = await findCollection(selector, in: services, json: json) else {
            return .collectionNotFound
        }
        var password: SecretData?
        if readsPassword {
            password = passwordReader.readPassword()
            guard password != nil else {
                let problem = CLIReport.Problem(
                    message: "No password arrived on standard input.",
                    hint: "Pass one line with the password, at most 1024 bytes, or leave out --password-stdin.")
                report(problem, exitCode: .usage, json: json)
                return .usage
            }
        }
        if collection.action.askPasswordEachRun && password == nil {
            let problem = CLIReport.Problem(
                message: "“\(collection.name)” asks for the password on every backup.",
                hint: "Pass the password on standard input with --password-stdin.")
            report(problem, exitCode: .failure, json: json)
            return .failure
        }

        let runner = services.runner
        let stream = runner.run(RunRequest(collection: collection, trigger: .commandLine, password: password))
        await interruption.begin(collection.id, runner: runner)
        var lastPhase: RunPhase?
        var lastPercent = -1
        var outcome: RunOutcome?
        for await progress in stream {
            if let final = progress.outcome {
                outcome = final
                continue
            }
            guard !quiet && !json else { continue }
            let percent = Int(progress.fractionCompleted * 100)
            if progress.phase != lastPhase || percent / 10 != lastPercent / 10 {
                output.writeError(renderer.progress(phase: progress.phase, fraction: progress.fractionCompleted))
                lastPhase = progress.phase
                lastPercent = percent
            }
        }
        await interruption.end()

        // A stream without a final snapshot means the run was dropped; treat it like a cancellation.
        let finalOutcome = outcome ?? .cancelled
        let exitCode = CLIExitCode.forOutcome(finalOutcome)
        let record = try? await services.history.records(for: collection.id, limit: 1).first
        let report = runReport(collection: collection, outcome: finalOutcome, exitCode: exitCode, record: record)
        if json {
            output.writeOutput(encoder.encode(report))
        } else if finalOutcome == .succeeded || finalOutcome == .succeededWithWarnings {
            output.writeOutput(renderer.run(report))
        } else {
            output.writeError(renderer.run(report))
        }
        return exitCode
    }

    private func runReport(
        collection: BackupCollection, outcome: RunOutcome, exitCode: CLIExitCode, record: RunRecord?
    ) -> CLIReport.Run {
        var error: CLIReport.Problem?
        if case .failed(let failure) = outcome { error = problem(for: failure) }
        // Only a record written by this run belongs into the report.
        let ownRecord = record.flatMap { $0.trigger == .commandLine && $0.outcome == outcome ? $0 : nil }
        let destinations = (ownRecord?.destinations ?? []).map { result -> CLIReport.DestinationResult in
            switch result.outcome {
            case .written(let fileName, let bytes):
                CLIReport.DestinationResult(
                    destinationID: result.destinationID.description, outcome: "written", fileName: fileName,
                    bytes: bytes)
            case .skipped:
                CLIReport.DestinationResult(destinationID: result.destinationID.description, outcome: "skipped")
            case .failed(let failure):
                CLIReport.DestinationResult(
                    destinationID: result.destinationID.description, outcome: "failed", error: problem(for: failure))
            }
        }
        return CLIReport.Run(
            collection: CLIReport.reference(collection), outcome: CLIReport.outcomeName(outcome),
            exitCode: exitCode.rawValue, error: error, fileCount: ownRecord?.fileCount,
            totalBytes: ownRecord?.totalBytes, startedAt: ownRecord?.startedAt, finishedAt: ownRecord?.finishedAt,
            destinations: destinations)
    }

    // MARK: Helpers

    private func findCollection(_ selector: String, in services: CLIServices, json: Bool) async -> BackupCollection? {
        let loaded = await services.collections.loadAll()
        do {
            return try CollectionLookup.find(selector, in: loaded.collections)
        } catch {
            report(
                CLIReport.Problem(message: error.message, hint: error.hint), exitCode: .collectionNotFound, json: json)
            return nil
        }
    }

    private func problem(for error: MacselectError) -> CLIReport.Problem {
        CLIReport.Problem(message: errorTexts.message(for: error), hint: errorTexts.hint(for: error))
    }

    /// Errors go to standard error as text, or to standard output as JSON so scripts read one stream.
    private func report(_ problem: CLIReport.Problem, exitCode: CLIExitCode, json: Bool) {
        if json {
            output.writeOutput(encoder.encode(CLIReport.Failure(error: problem, exitCode: exitCode.rawValue)))
        } else {
            output.writeError(renderer.problem(problem))
        }
    }

    private static func byName(_ lhs: BackupCollection, _ rhs: BackupCollection) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
