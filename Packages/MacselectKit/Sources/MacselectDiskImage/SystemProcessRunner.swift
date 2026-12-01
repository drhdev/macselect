import Foundation
import MacselectModel
import MacselectPorts

/// Runs external programs with Foundation `Process`: absolute executable path, argument list, never a shell.
///
/// - The optional `standardInput` secret is written to a pipe and the pipe is closed right afterwards, so
///   passwords never appear in the argument list (`ps`) or in files.
/// - Cancelling the calling task terminates the process (`SIGTERM`, after a grace period `SIGKILL`) and the
///   call throws `MacselectError.cancelled`.
/// - `lowPriority` starts the process with background quality of service (CLAUDE.md 3a).
/// - Standard output and error are read concurrently while the process runs, so a full pipe never blocks it.
public struct SystemProcessRunner: ProcessRunning {
    /// Output beyond this size is read and discarded, so memory stays bounded.
    public static let maximumOutputBytes = 16 * 1024 * 1024
    /// Time between `SIGTERM` and `SIGKILL` after cancellation.
    public static let terminationGracePeriod: Duration = .seconds(5)

    public init() {}

    /// Starts the program and waits for it to exit.
    /// - Parameter request: absolute executable, arguments, optional stdin secret and priority.
    /// - Returns: exit code and collected output for every exit code.
    /// - Throws: `.processFailed` when the program cannot start or the path is not absolute,
    ///   `.cancelled` when the calling task was cancelled.
    public func run(_ request: ProcessRequest) async throws(MacselectError) -> ProcessResult {
        let executablePath = request.executable.path(percentEncoded: false)
        guard Self.isAbsoluteFileURL(request.executable) else {
            throw .processFailed(
                executable: executablePath, exitCode: -1, detail: "The program path must be absolute.")
        }
        if Task.isCancelled { throw .cancelled }
        let execution = ProcessExecution(request: request, gracePeriod: Self.terminationGracePeriod)
        let outcome = await withTaskCancellationHandler {
            await execution.run(outputLimit: Self.maximumOutputBytes)
        } onCancel: {
            execution.cancel()
        }
        return try outcome.get()
    }

    /// `true` for `file://` URLs whose path starts at the root directory.
    static func isAbsoluteFileURL(_ url: URL) -> Bool {
        url.isFileURL && url.path(percentEncoded: false).hasPrefix("/")
    }
}
