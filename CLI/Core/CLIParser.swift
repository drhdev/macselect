import Foundation

/// A command line that cannot be understood. Messages are plain English with a hint, like every CLI text.
nonisolated enum CLIUsageError: Error, Hashable, Sendable {
    case missingCommand
    case unknownCommand(String)
    case unknownOption(String)
    case missingCollection(command: String)
    case unexpectedArgument(String)
    case optionNotAllowed(option: String, command: String)

    /// What went wrong.
    var message: String {
        switch self {
        case .missingCommand:
            "No command given."
        case .unknownCommand(let command):
            "“\(command)” is not a macselect command."
        case .unknownOption(let option):
            "“\(option)” is not a known option."
        case .missingCollection(let command):
            "“\(command)” needs the name of a collection."
        case .unexpectedArgument(let argument):
            "Unexpected argument “\(argument)”."
        case .optionNotAllowed(let option, let command):
            "“\(option)” can’t be used with “\(command)”."
        }
    }

    /// What to do about it.
    var hint: String {
        switch self {
        case .missingCommand, .unknownCommand, .unknownOption, .optionNotAllowed:
            "Run “macselect help” to see the commands and options."
        case .missingCollection:
            "Run “macselect list” to see your collections."
        case .unexpectedArgument:
            "Put a collection name that contains spaces in quotes, e.g. macselect run \"Passwords & Keys\"."
        }
    }
}

/// Parses the arguments of the `macselect` tool without third-party libraries (no dependencies allowed).
///
/// Grammar: `macselect [options] <command> [<collection>] [options]`. Options may appear anywhere;
/// `--` ends the options, so a collection called `--json` can still be named.
nonisolated enum CLIParser {
    /// Parses `arguments` (without the program name).
    static func parse(_ arguments: [String]) throws(CLIUsageError) -> CLIInvocation {
        var format = CLIOutputFormat.text
        var isQuiet = false
        var readsPassword = false
        var wantsHelp = false
        var wantsVersion = false
        var positional: [String] = []
        var optionsEnded = false

        for argument in arguments {
            if optionsEnded || !argument.hasPrefix("-") || argument == "-" {
                positional.append(argument)
                continue
            }
            switch argument {
            case "--":
                optionsEnded = true
            case "--json":
                format = .json
            case "--quiet", "-q":
                isQuiet = true
            case "--password-stdin":
                readsPassword = true
            case "--help", "-h":
                wantsHelp = true
            case "--version":
                wantsVersion = true
            default:
                throw .unknownOption(argument)
            }
        }

        if wantsHelp { return CLIInvocation(command: .help, format: format, isQuiet: isQuiet) }
        if wantsVersion && positional.isEmpty {
            return CLIInvocation(command: .version, format: format, isQuiet: isQuiet)
        }
        guard let name = positional.first else { throw .missingCommand }
        let operands = Array(positional.dropFirst())
        if readsPassword && name != "run" { throw .optionNotAllowed(option: "--password-stdin", command: name) }

        let command: CLICommand
        switch name {
        case "list":
            if let extra = operands.first { throw .unexpectedArgument(extra) }
            command = .list
        case "preview":
            command = .preview(collection: try collection(of: name, from: operands))
        case "run":
            command = .run(
                collection: try collection(of: name, from: operands), readsPasswordFromStandardInput: readsPassword)
        case "help":
            command = .help
        case "version":
            if let extra = operands.first { throw .unexpectedArgument(extra) }
            command = .version
        default:
            throw .unknownCommand(name)
        }
        return CLIInvocation(command: command, format: format, isQuiet: isQuiet)
    }

    /// The single collection operand of `preview` and `run`.
    private static func collection(of command: String, from operands: [String]) throws(CLIUsageError) -> String {
        guard let first = operands.first, !first.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw .missingCollection(command: command)
        }
        if operands.count > 1 { throw .unexpectedArgument(operands[1]) }
        return first
    }

    /// The text of `macselect help`.
    static let usage = """
        macselect – back up collections of files into encrypted disk images.

        Usage:
          macselect list [--json]
          macselect preview <collection> [--json]
          macselect run <collection> [--json] [--quiet] [--password-stdin]
          macselect help | --help
          macselect --version

        Commands:
          list       Show all collections and their last backup.
          preview    Show what a backup of the collection would contain right now.
          run        Back up the collection now and wait until it is finished.

        Options:
          --json             Write the result as JSON to standard output.
          --quiet, -q        Don’t show progress on standard error.
          --password-stdin   Read the image password from standard input (one line), for
                             collections that ask for the password on every backup.
          --                 Treat everything after it as a collection name.

        A collection is named by its name (case doesn’t matter) or its ID.

        Exit codes:
          0    Success.
          1    The backup or the command failed.
          2    The backup finished, but some items were missing or outdated.
          64   The command line is incomplete or wrong.
          66   No collection with this name or ID, or the name is ambiguous.
          75   Temporarily not possible (destination unreachable, already running); try again later.
          130  Cancelled (Ctrl-C). Nothing half-finished is left behind.

        """
}
