/// Which password protects a collection's images (concept §12.3). Never contains the secret itself.
public enum PasswordRef: Hashable, Sendable, Codable {
    /// The global default password from the settings; its version is `AppSettings.defaultPasswordVersion`.
    case `default`
    /// A password of its own for this collection. A new own password gets the next version, so older images
    /// stay readable with the password they were made with (keychain account `collection.<UUID>.v<n>`, E18).
    case collection(CollectionID, version: Int = 1)

    /// The version of an own collection password; `nil` for the default password.
    public var collectionVersion: Int? {
        if case .collection(_, let version) = self { return version }
        return nil
    }

    // MARK: Codable

    /// JSON: `"default"` or `{"collection": "<UUID>", "version": n}`. Files written before versions were
    /// recorded have no `version`; they decode as version 1, the version those builds stored.
    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let value = try? single.decode(String.self) {
            guard value == "default" else {
                throw DecodingError.dataCorruptedError(in: single, debugDescription: "Unknown password ref \(value)")
            }
            self = .default
            return
        }
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let id: CollectionID = try container.decode("collection")
        let version: Int = try container.decodeIfPresent("version") ?? 1
        self = .collection(id, version: version)
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .default:
            var container = encoder.singleValueContainer()
            try container.encode("default")
        case .collection(let id, let version):
            var container = encoder.container(keyedBy: AnyCodingKey.self)
            try container.encode(id, for: "collection")
            try container.encode(version, for: "version")
        }
    }
}

/// Records which password version was used for a run, so restoring can name the right password.
public struct PasswordStamp: Hashable, Sendable, Codable {
    public var ref: PasswordRef
    public var version: Int

    public init(ref: PasswordRef, version: Int) {
        self.ref = ref
        self.version = version
    }
}
