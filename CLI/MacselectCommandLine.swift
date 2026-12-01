import Foundation
import os

/// Entry point of the `macselect` command-line tool (`macselect run|list|preview <collection>`).
///
/// Parsing, execution and output live in `CLI/Core/` and are tested with fakes; this file only wires the
/// real adapters and the process streams, then exits with the command's exit code.
@main
enum MacselectCommandLine {
    private static let logger = Logger(subsystem: "local.macselect", category: "cli")

    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let output = StandardStreams()
        let interruption = CLIRunInterruption()
        let signals = SignalForwarder(interruption: interruption, output: output)
        let runner = CLICommandRunner(
            services: { CommandLineComposition.makeServices() }, output: output,
            passwordReader: StandardInputPasswordReader(), interruption: interruption,
            errorTexts: ErrorTexts.detect(
                candidates: ErrorTexts.candidateBundleURLs(
                    executableURL: Bundle.main.executableURL, mainResourceURL: Bundle.main.resourceURL)),
            version: CommandLineComposition.version(of: .main))
        let exitCode = await runner.execute(arguments: arguments)
        logger.info("Command finished with exit code \(exitCode.rawValue, privacy: .public)")
        withExtendedLifetime(signals) {}
        exit(exitCode.rawValue)
    }
}
