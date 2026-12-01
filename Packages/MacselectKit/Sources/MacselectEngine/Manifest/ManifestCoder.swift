import Foundation
import MacselectModel

/// Reads and writes `_macselect/manifest.json`. Dates keep fractional seconds so that continuous archives
/// can compare modification dates exactly. Also used by restore to read the manifest of an image.
public enum ManifestCoder {
    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// Encodes the manifest as pretty-printed JSON with sorted keys.
    /// - Parameter manifest: the manifest to encode.
    /// - Returns: UTF-8 JSON.
    /// - Throws: `writeFailed` when encoding fails.
    public static func encode(_ manifest: Manifest) throws(MacselectError) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(dateStyle))
        }
        do {
            return try encoder.encode(manifest)
        } catch {
            throw .writeFailed(path: Manifest.fileName, detail: String(describing: error))
        }
    }

    /// Decodes a manifest. Accepts ISO 8601 dates with and without fractional seconds.
    /// - Parameter data: UTF-8 JSON.
    /// - Returns: the manifest.
    /// - Throws: `unsupportedSchemaVersion` for manifests of a newer macselect, `readFailed` otherwise.
    public static func decode(_ data: Data) throws(MacselectError) -> Manifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? dateStyle.parse(text) { return date }
            return try Date(text, strategy: .iso8601)
        }
        let manifest: Manifest
        do {
            manifest = try decoder.decode(Manifest.self, from: data)
        } catch {
            throw .readFailed(path: Manifest.fileName, detail: String(describing: error))
        }
        guard manifest.schemaVersion <= Manifest.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(manifest.schemaVersion)
        }
        return manifest
    }
}
