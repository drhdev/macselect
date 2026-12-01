import Darwin
import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// One launch of one `Process`. Launch, cancellation and termination are serialized by a mutex, so a
/// cancellation that arrives before the launch prevents it and one that arrives later terminates it.
final class ProcessExecution: Sendable {
    private struct Control: ~Copyable {
        let process: Process
        var launched = false
        var cancelled = false
    }

    private let control: Mutex<Control>
    private let executablePath: String
    private let standardInput: SecretData?
    private let inputPipe: Pipe?
    private let outputPipe = Pipe()
    private let errorPipe = Pipe()
    private let gracePeriod: Duration

    init(request: ProcessRequest, gracePeriod: Duration) {
        let process = Process()
        process.executableURL = request.executable
        process.arguments = request.arguments
        process.qualityOfService = request.lowPriority ? .background : .userInitiated
        executablePath = request.executable.path(percentEncoded: false)
        standardInput = request.standardInput
        inputPipe = request.standardInput == nil ? nil : Pipe()
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        control = Mutex(Control(process: process))
        self.gracePeriod = gracePeriod
    }

    // MARK: Running

    /// Launches the process, feeds stdin, collects the output and waits for the exit.
    func run(outputLimit: Int) async -> Result<ProcessResult, MacselectError> {
        let (exits, exitContinuation) = AsyncStream.makeStream(of: Int32.self, bufferingPolicy: .bufferingNewest(1))
        if let launchError = launch(onExit: exitContinuation) {
            return .failure(launchError)
        }
        DiskImageLog.process.debug(
            "Started \(self.executablePath, privacy: .public) (stdin: \(self.standardInput != nil, privacy: .public))")
        writeStandardInput()

        async let output = Self.collect(outputPipe.fileHandleForReading, limit: outputLimit)
        async let errors = Self.collect(errorPipe.fileHandleForReading, limit: outputLimit)
        var exitCode: Int32 = -1
        for await code in exits {
            exitCode = code
        }
        let result = ProcessResult(exitCode: exitCode, standardOutput: await output, standardError: await errors)

        if control.withLock({ $0.cancelled }) || Task.isCancelled {
            DiskImageLog.process.info("\(self.executablePath, privacy: .public) was cancelled")
            return .failure(.cancelled)
        }
        DiskImageLog.process.debug("\(self.executablePath, privacy: .public) exited with \(exitCode, privacy: .public)")
        return .success(result)
    }

    /// Terminates the process if it runs, or prevents its launch. Safe to call from any thread, repeatedly.
    func cancel() {
        let shouldEscalate = control.withLock { state -> Bool in
            state.cancelled = true
            guard state.launched, state.process.isRunning else { return false }
            state.process.terminate()
            return true
        }
        guard shouldEscalate else { return }
        let gracePeriod = gracePeriod
        Task.detached(priority: .utility) { [self] in
            try? await Task.sleep(for: gracePeriod, tolerance: .seconds(1))
            killIfStillRunning()
        }
    }

    // MARK: Helpers

    private func launch(onExit continuation: AsyncStream<Int32>.Continuation) -> MacselectError? {
        control.withLock { state -> MacselectError? in
            if state.cancelled {
                continuation.finish()
                return .cancelled
            }
            state.process.terminationHandler = { finished in
                continuation.yield(finished.terminationStatus)
                continuation.finish()
            }
            if let writer = inputPipe?.fileHandleForWriting {
                // A program that exits without reading stdin must not kill us with SIGPIPE.
                _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            }
            do {
                try state.process.run()
            } catch {
                continuation.finish()
                return .processFailed(
                    executable: executablePath, exitCode: -1, detail: error.localizedDescription)
            }
            state.launched = true
            return nil
        }
    }

    /// Writes the secret directly from its buffer into the pipe (no intermediate copy) and closes the pipe.
    private func writeStandardInput() {
        guard let standardInput, let writer = inputPipe?.fileHandleForWriting else { return }
        let descriptor = writer.fileDescriptor
        standardInput.withUnsafeBytes { buffer in
            guard var address = buffer.baseAddress else { return }
            var remaining = buffer.count
            while remaining > 0 {
                let written = Darwin.write(descriptor, address, remaining)
                if written < 0 {
                    if errno == EINTR { continue }
                    DiskImageLog.process.error("Writing stdin failed (errno \(errno, privacy: .public))")
                    return
                }
                remaining -= written
                address += written
            }
        }
        do {
            try writer.close()
        } catch {
            DiskImageLog.process.error("Closing stdin failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func killIfStillRunning() {
        control.withLock { state in
            guard state.process.isRunning else { return }
            DiskImageLog.process.error("\(self.executablePath, privacy: .public) ignored SIGTERM, sending SIGKILL")
            kill(state.process.processIdentifier, SIGKILL)
        }
    }

    /// Reads until end of file. Bytes beyond `limit` are discarded but still drained.
    private static func collect(_ handle: FileHandle, limit: Int) async -> Data {
        var data = Data()
        do {
            for try await byte in handle.bytes where data.count < limit {
                data.append(byte)
            }
        } catch {
            DiskImageLog.process.error("Reading process output failed: \(error.localizedDescription, privacy: .public)")
        }
        return data
    }
}
