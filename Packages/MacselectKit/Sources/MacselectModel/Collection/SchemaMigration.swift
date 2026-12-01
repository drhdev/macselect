import Foundation

/// Migration hook for collection files. Each step lifts the raw JSON object by one schema version
/// before decoding, so old files keep loading after model changes.
public enum SchemaMigration {
    /// A step that turns a JSON object of version `n` into version `n + 1`.
    public typealias Step = @Sendable ([String: Any]) -> [String: Any]

    /// Steps indexed by their source version. Version 1 is current, so there are none yet.
    public static let steps: [Int: Step] = [:]

    /// Reads `schemaVersion` from raw JSON data without decoding the whole collection.
    public static func schemaVersion(of data: Data) -> Int? {
        struct Probe: Decodable { var schemaVersion: Int? }
        return (try? JSONDecoder().decode(Probe.self, from: data))?.schemaVersion ?? 1
    }

    /// Applies all steps from the file's version up to the current one.
    /// Returns the data unchanged when no step is needed.
    public static func migrate(_ data: Data) throws -> Data {
        guard var version = schemaVersion(of: data), version < BackupCollection.currentSchemaVersion else {
            return data
        }
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return data
        }
        while version < BackupCollection.currentSchemaVersion {
            guard let step = steps[version] else { break }
            object = step(object)
            version += 1
            object["schemaVersion"] = version
        }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}
