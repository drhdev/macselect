import Darwin
import Foundation
import Synchronization

/// The one writer of the stage-2 ledger (plan §9): every test records what it is about to create in the system,
/// **before** creating it, as one JSON line `{"identifier":…,"kind":…,"path":…}`. `scripts/test-env/cleanup.sh`
/// processes the lines in reverse order.
///
/// Concurrent tests must never lose a line (T1 run 1 lost one with `seekToEnd` + `write`). Each line is therefore
/// written with a single `write(2)` on a descriptor opened with `O_APPEND`, so the kernel positions every write at
/// the end of the file, also across processes; an in-process lock additionally serializes the writers.
public enum TestLedger {
    /// What a ledger line describes; the raw values are the kinds `cleanup.sh` understands.
    public enum Kind: String, Sendable, CaseIterable {
        /// An attached disk image file; cleanup detaches it and deletes the file.
        case image
        case file
        case directory
        case mount
        case volume
        /// Identifier `<service>/<account>`.
        case keychainGenericPassword = "keychain-generic-password"
        /// Identifier `<prefix>/<user>@<url>`.
        case keychainInternetPassword = "keychain-internet-password"
        case launchd
        case loginItem = "login-item"
        case app
    }

    /// Why a line could not be recorded. A test must stop then, before it creates anything.
    public struct RecordingError: Error, CustomStringConvertible, Equatable {
        public var description: String
    }

    private static let lock = Mutex(0)

    /// Records an entry in the ledger named by `MACSELECT_TEST_LEDGER` (`SystemTests.ledgerURL`).
    /// - Parameters:
    ///   - kind: what is about to be created.
    ///   - identifier: e.g. the volume name or the keychain service and account; never a secret.
    ///   - path: the file system location, if any.
    /// - Throws: `RecordingError` if no ledger is configured or the line could not be written.
    public static func record(kind: Kind, identifier: String, path: URL? = nil) throws(RecordingError) {
        guard let ledger = SystemTests.ledgerURL else {
            throw RecordingError(description: "MACSELECT_TEST_LEDGER is not set; stage-2 tests need a ledger.")
        }
        try append(kind: kind, identifier: identifier, path: path, to: ledger)
    }

    /// Appends one entry to `ledger`, creating the file with permissions `0600` if it is missing.
    /// Safe to call from many tasks and processes at the same time.
    public static func append(kind: Kind, identifier: String, path: URL?, to ledger: URL) throws(RecordingError) {
        let line = try encodedLine(kind: kind, identifier: identifier, path: path)
        let ledgerPath = ledger.path(percentEncoded: false)
        try lock.withLock { count throws(RecordingError) in
            let descriptor = open(ledgerPath, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0o600)
            guard descriptor >= 0 else {
                throw RecordingError(description: "Cannot open the ledger \(ledgerPath): \(errorText()).")
            }
            defer { close(descriptor) }
            try writeCompletely(line, to: descriptor, ledgerPath: ledgerPath)
            // The entry must survive a crash right after this call, when the object is being created.
            _ = fsync(descriptor)
            count += 1
        }
    }

    // MARK: Helpers

    static func encodedLine(kind: Kind, identifier: String, path: URL?) throws(RecordingError) -> [UInt8] {
        let entry = [
            "kind": kind.rawValue,
            "identifier": identifier,
            "path": path?.path(percentEncoded: false) ?? "",
        ]
        do {
            let data = try JSONSerialization.data(
                withJSONObject: entry, options: [.sortedKeys, .withoutEscapingSlashes])
            return Array(data) + [UInt8(ascii: "\n")]
        } catch {
            throw RecordingError(description: "Cannot encode the ledger entry: \(error.localizedDescription)")
        }
    }

    /// One `write` normally writes the whole line; a short write (only possible for huge lines or on signals)
    /// is continued, still positioned at the end by `O_APPEND`.
    private static func writeCompletely(
        _ line: [UInt8], to descriptor: Int32, ledgerPath: String
    ) throws(RecordingError) {
        var offset = 0
        while offset < line.count {
            let written = line.withUnsafeBytes { buffer -> Int in
                guard let base = buffer.baseAddress else { return 0 }
                return Darwin.write(descriptor, base + offset, buffer.count - offset)
            }
            if written < 0 {
                if errno == EINTR { continue }
                throw RecordingError(description: "Cannot write to the ledger \(ledgerPath): \(errorText()).")
            }
            offset += written
        }
    }

    private static func errorText() -> String {
        String(cString: strerror(errno))
    }
}
