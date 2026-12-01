import Foundation
import MacselectModel

/// JSON encoders and decoders shared by all stores, so every file uses the same readable format.
enum StoreCoding {
    /// Readable, stable output for collection and settings files (concept §4.1: checkable by hand, Git friendly).
    static func documentEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom(encodeDate)
        return encoder
    }

    /// Compact single-line output for JSON Lines. JSON escapes line breaks inside strings,
    /// so one record never spans two lines.
    static func lineEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom(encodeDate)
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(decodeDate)
        return decoder
    }

    /// Encodes a value and maps failures to `writeFailed` for `url`.
    static func encode<Value: Encodable>(
        _ value: Value, with encoder: JSONEncoder, for url: URL
    ) throws(MacselectError) -> Data {
        do {
            return try encoder.encode(value)
        } catch {
            throw .writeFailed(path: url.path(percentEncoded: false), detail: String(describing: error))
        }
    }

    // MARK: Dates

    // ISO 8601 with fractional seconds: readable and precise enough for history ordering.
    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private static func encodeDate(_ date: Date, to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(date.formatted(dateStyle))
    }

    private static func decodeDate(from decoder: any Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        if let date = try? dateStyle.parse(text) { return date }
        // Handwritten files may omit the fractional seconds.
        if let date = try? Date.ISO8601FormatStyle().parse(text) { return date }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date \(text)")
    }
}
