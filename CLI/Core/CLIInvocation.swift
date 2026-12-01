import Foundation

/// What the user asked the `macselect` command-line tool to do.
///
/// The files in `CLI/Core/` import only Foundation, `MacselectModel` and `MacselectPorts`, so the package's
/// test target can compile them as well (see `Tests/MacselectUITests/Services/CommandLine`).
nonisolated enum CLICommand: Hashable, Sendable {
    /// `macselect list`: all collections with their last run.
    case list
    /// `macselect preview <collection>`: what a run would back up right now.
    case preview(collection: String)
    /// `macselect run <collection>`: backs the collection up and waits for the result.
    case run(collection: String, readsPasswordFromStandardInput: Bool)
    /// `macselect help` or `--help`.
    case help
    /// `macselect --version`.
    case version
}

/// How results are written to standard output.
nonisolated enum CLIOutputFormat: Hashable, Sendable {
    /// Readable lines for people.
    case text
    /// One JSON document for scripts (`--json`).
    case json
}

/// A parsed command line: the command plus the global options.
nonisolated struct CLIInvocation: Hashable, Sendable {
    var command: CLICommand
    var format: CLIOutputFormat
    /// `--quiet`: no progress lines on standard error.
    var isQuiet: Bool

    init(command: CLICommand, format: CLIOutputFormat = .text, isQuiet: Bool = false) {
        self.command = command
        self.format = format
        self.isQuiet = isQuiet
    }
}
