/// Which password protects a collection's images (concept §12.3). Never contains the secret itself.
public enum PasswordRef: Hashable, Sendable, Codable {
    /// The global default password from the settings.
    case `default`
    /// A password of its own for this collection.
    case collection(CollectionID)

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let value = try? single.decode(String.self) {
            guard value == "default" else {
                throw DecodingError.dataCorruptedError(in: single, debugDescription: "Unknown password ref \(value)")
            }
            self = .default
            return
        }
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        self = .collection(try container.decode("collection"))
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .default:
            var container = encoder.singleValueContainer()
            try container.encode("default")
        case .collection(let id):
            var container = encoder.container(keyedBy: AnyCodingKey.self)
            try container.encode(id, for: "collection")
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
