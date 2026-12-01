import Foundation
import MacselectModel

/// Changes to the file system in folders macselect owns: app data, temporary images and destinations.
/// Never used on source folders. Implemented by A5.
public protocol FileWriting: Sendable {
    /// Creates a folder and its parents. `ownerOnly` sets permissions to `0700`.
    func createDirectory(at url: URL, ownerOnly: Bool) async throws(MacselectError)

    /// Writes data atomically. `ownerOnly` sets permissions to `0600`.
    func write(_ data: Data, to url: URL, ownerOnly: Bool) async throws(MacselectError)

    func readData(at url: URL) async throws(MacselectError) -> Data

    /// Appends one line to a JSON Lines file, creating it if needed.
    func appendLine(_ line: Data, to url: URL) async throws(MacselectError)

    func moveItem(from source: URL, to destination: URL) async throws(MacselectError)

    /// Removes a file or folder. Missing items are not an error.
    func removeItem(at url: URL) async throws(MacselectError)

    func setExtendedAttribute(_ name: String, value: Data, at url: URL) async throws(MacselectError)

    /// Returns `nil` when the attribute is not set.
    func extendedAttribute(_ name: String, at url: URL) async throws(MacselectError) -> Data?
}
