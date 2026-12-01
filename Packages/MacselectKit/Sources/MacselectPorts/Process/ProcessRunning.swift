import Foundation
import MacselectModel

/// Starting an external program, always with an absolute path and an argument list, never via a shell.
public struct ProcessRequest: Sendable {
    public var executable: URL
    public var arguments: [String]
    /// Written to stdin and then closed, e.g. the image password for `-stdinpass`.
    public var standardInput: SecretData?
    /// Runs with background priority; used for runs not started by the user (CLAUDE.md 3a).
    public var lowPriority: Bool

    public init(executable: URL, arguments: [String], standardInput: SecretData? = nil, lowPriority: Bool = false) {
        self.executable = executable
        self.arguments = arguments
        self.standardInput = standardInput
        self.lowPriority = lowPriority
    }
}

public struct ProcessResult: Hashable, Sendable {
    public var exitCode: Int32
    public var standardOutput: Data
    public var standardError: Data

    public init(exitCode: Int32, standardOutput: Data, standardError: Data) {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

/// Runs external programs. Cancelling the calling task terminates the process. Implemented by A4.
public protocol ProcessRunning: Sendable {
    /// Returns the result for every exit code; throws only when the program cannot start or is cancelled.
    func run(_ request: ProcessRequest) async throws(MacselectError) -> ProcessResult
}
