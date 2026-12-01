import Foundation
import MacselectModel

/// Decodes `_macselect/manifest.json` from a mounted image. Dates are ISO 8601 with or without
/// fractional seconds, like all macselect JSON files.
nonisolated enum ManifestReader {
    /// Location of the manifest inside a mounted image.
    static func manifestURL(in mountPoint: URL) -> URL {
        mountPoint.appending(path: Manifest.folderName, directoryHint: .isDirectory)
            .appending(path: Manifest.fileName)
    }

    /// - Parameters:
    ///   - data: the content of `manifest.json`.
    ///   - url: its location, for the error message.
    /// - Returns: the manifest.
    /// - Throws: `readFailed` when it is not a macselect manifest, `unsupportedSchemaVersion`
    ///   when a newer macselect wrote it.
    static func decode(_ data: Data, from url: URL) throws(MacselectError) -> Manifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(decodeDate)
        let manifest: Manifest
        do {
            manifest = try decoder.decode(Manifest.self, from: data)
        } catch {
            throw .readFailed(path: url.path(percentEncoded: false), detail: String(describing: error))
        }
        if manifest.schemaVersion > Manifest.currentSchemaVersion {
            throw .unsupportedSchemaVersion(manifest.schemaVersion)
        }
        return manifest
    }

    private static func decodeDate(from decoder: any Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        if let seconds = try? container.decode(Double.self) {
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        let text = try container.decode(String.self)
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) { return date }
        if let date = try? Date.ISO8601FormatStyle().parse(text) { return date }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date \(text)")
    }
}
