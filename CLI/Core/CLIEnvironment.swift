import Foundation
import MacselectModel
import MacselectPorts

/// The ports the commands need. The real composition lives in `CLI/Composition/`, tests pass fakes.
nonisolated struct CLIServices: Sendable {
    var collections: any CollectionStoring
    var history: any HistoryStoring
    /// Resolves without cache: the tool runs once per call.
    var resolver: any CollectionResolving
    var runner: any RunExecuting
    var paths: AppPaths

    init(
        collections: any CollectionStoring, history: any HistoryStoring, resolver: any CollectionResolving,
        runner: any RunExecuting, paths: AppPaths
    ) {
        self.collections = collections
        self.history = history
        self.resolver = resolver
        self.runner = runner
        self.paths = paths
    }
}

/// Where the tool writes. Results go to standard output, progress and errors to standard error.
nonisolated protocol CLIOutputWriting: Sendable {
    func writeOutput(_ text: String)
    func writeError(_ text: String)
}

/// Reads the password for `--password-stdin`. Returns `nil` when nothing was entered.
nonisolated protocol CLIPasswordReading: Sendable {
    func readPassword() -> SecretData?
}

/// Lets Ctrl-C cancel the active run through `RunExecuting.cancel(_:)`, so the executor can clean up and the
/// tool exits only after the final snapshot. Cancelling the consuming task instead would end the stream early.
actor CLIRunInterruption {
    private var active: (runner: any RunExecuting, collection: CollectionID)?
    private(set) var wasInterrupted = false
    /// Set once a `run` command starts; from then on Ctrl-C cancels the run instead of ending the tool.
    private var isRunCommand = false

    init() {}

    /// Called when the `run` command starts, before the run is submitted.
    func prepareForRun() {
        isRunCommand = true
    }

    func begin(_ collection: CollectionID, runner: any RunExecuting) {
        active = (runner, collection)
        if wasInterrupted { Task { await runner.cancel(collection) } }
    }

    func end() {
        active = nil
    }

    /// Called from the signal handler.
    /// - Returns: `true` when the tool may end right away (no `run` command, so nothing to clean up).
    @discardableResult
    func interrupt() async -> Bool {
        wasInterrupted = true
        guard isRunCommand else { return true }
        guard let active else { return false }
        await active.runner.cancel(active.collection)
        return false
    }
}

/// Extracts the password line from standard input: the bytes up to the first line break.
nonisolated enum CLIPasswordInput {
    static func secret(from bytes: [UInt8]) -> SecretData? {
        var line = bytes.prefix { $0 != UInt8(ascii: "\n") }
        if line.last == UInt8(ascii: "\r") { line = line.dropLast() }
        return line.isEmpty ? nil : SecretData(bytes: Array(line))
    }
}
