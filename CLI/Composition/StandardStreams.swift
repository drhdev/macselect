import Darwin
import Foundation
import MacselectPorts

/// Writes to the process's standard output and standard error.
struct StandardStreams: CLIOutputWriting {
    func writeOutput(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    func writeError(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }
}

/// Reads the password for `--password-stdin`: without echo from the terminal, or one line from a pipe.
/// The buffers are wiped after use; the password is never logged or written anywhere.
struct StandardInputPasswordReader: CLIPasswordReading {
    /// Longest password accepted from a terminal, in bytes.
    private static let maximumLength = 1024

    func readPassword() -> SecretData? {
        isatty(STDIN_FILENO) == 1 ? readFromTerminal() : readFromPipe()
    }

    private func readFromTerminal() -> SecretData? {
        var buffer = [CChar](repeating: 0, count: Self.maximumLength + 1)
        defer { wipe(&buffer) }
        guard readpassphrase("Password: ", &buffer, buffer.count, RPP_REQUIRE_TTY) != nil else { return nil }
        let length = buffer.firstIndex(of: 0) ?? 0
        let bytes = buffer[..<length].map { UInt8(bitPattern: $0) }
        return bytes.isEmpty ? nil : SecretData(bytes: bytes)
    }

    private func readFromPipe() -> SecretData? {
        var collected: [UInt8] = []
        defer { wipe(&collected) }
        // Reads only up to the first line break, so later input stays untouched.
        var byte: UInt8 = 0
        while collected.count <= Self.maximumLength, read(STDIN_FILENO, &byte, 1) == 1 {
            if byte == UInt8(ascii: "\n") { break }
            collected.append(byte)
        }
        byte = 0
        return CLIPasswordInput.secret(from: collected)
    }

    private func wipe<Element: BinaryInteger>(_ buffer: inout [Element]) {
        for index in buffer.indices { buffer[index] = 0 }
    }
}

/// Turns SIGINT and SIGTERM into a cancellation of the active run. Bridges the C signal API with a
/// `DispatchSource`, the one place where the tool uses Dispatch (CLAUDE.md §3).
final class SignalForwarder {
    private let sources: [any DispatchSourceSignal]

    init(interruption: CLIRunInterruption, output: any CLIOutputWriting) {
        sources = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global(qos: .userInitiated))
            source.setEventHandler {
                output.writeError("Cancelling; cleaning up…\n")
                Task { await interruption.interrupt() }
            }
            source.activate()
            return source
        }
    }

    deinit {
        for source in sources { source.cancel() }
    }
}
