import Foundation

/// The one JSON configuration of `_macselect/manifest.json`: the run pipeline writes with it, restore reads
/// with it (E27). Dates are ISO 8601 with fractional seconds, so continuous archives can compare
/// modification dates exactly; reading also accepts ISO 8601 without fractions.
public enum ManifestCoding {
    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let wholeSecondStyle = Date.ISO8601FormatStyle()

    /// Pretty-printed JSON with sorted keys and fractional-second ISO 8601 dates.
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(fractionalStyle))
        }
        return encoder
    }

    /// Accepts ISO 8601 dates with and without fractional seconds.
    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? fractionalStyle.parse(text) { return date }
            if let date = try? wholeSecondStyle.parse(text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date \(text)")
        }
        return decoder
    }

    /// Encodes a manifest.
    /// - Throws: `writeFailed` when encoding fails.
    public static func encode(_ manifest: Manifest) throws(MacselectError) -> Data {
        do {
            return try encoder().encode(manifest)
        } catch {
            throw .writeFailed(path: Manifest.fileName, detail: String(describing: error))
        }
    }

    /// Decodes a manifest.
    /// - Parameters:
    ///   - data: UTF-8 JSON.
    ///   - path: where the data came from, for the error message.
    /// - Returns: the manifest.
    /// - Throws: `unsupportedSchemaVersion` for manifests of a newer macselect, `readFailed` otherwise.
    public static func decode(_ data: Data, path: String = Manifest.fileName) throws(MacselectError) -> Manifest {
        let manifest: Manifest
        do {
            manifest = try decoder().decode(Manifest.self, from: data)
        } catch {
            throw .readFailed(path: path, detail: String(describing: error))
        }
        guard manifest.schemaVersion <= Manifest.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(manifest.schemaVersion)
        }
        return manifest
    }
}
