import Foundation

/// Encodes reports for `--json`: sorted keys, ISO 8601 dates, one document followed by a line break.
nonisolated struct CLIJSONEncoder: Sendable {
    init() {}

    func encode(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(value)
            return String(decoding: data, as: UTF8.self) + "\n"
        } catch {
            // Only plain value types are encoded; this cannot fail in practice. Still answer with valid JSON.
            return "{\"error\":{\"message\":\"The result could not be written as JSON.\"},\"exitCode\":1}\n"
        }
    }
}
