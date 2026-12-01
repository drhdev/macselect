import Foundation

/// Where a collection's images go (concept §7.5). A collection can have several destinations.
public struct Destination: Hashable, Sendable, Codable, Identifiable {
    public enum Kind: Hashable, Sendable {
        /// A folder on any mounted volume.
        case localFolder(SourceRef)
        /// A removable drive, identified by its volume UUID, never by name.
        case removableVolume(volumeUUID: String, subfolder: String, ejectAfterRun: Bool)
        /// An SMB or NFS share. The password lives in the keychain under the URL and user name.
        case networkShare(url: URL, username: String?)
    }

    public enum NetworkProtocol: String, Hashable, Sendable, Codable {
        case smb
        case nfs
    }

    public var id: DestinationID
    public var kind: Kind
    public var retention: Retention

    public init(id: DestinationID = DestinationID(), kind: Kind, retention: Retention = .keepLast(5)) {
        self.id = id
        self.kind = kind
        self.retention = retention
    }

    /// The protocol of a network share, derived from the URL scheme; `nil` for other kinds or unknown schemes.
    public var networkProtocol: NetworkProtocol? {
        guard case .networkShare(let url, _) = kind, let scheme = url.scheme?.lowercased() else { return nil }
        return NetworkProtocol(rawValue: scheme)
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decodeIfPresent("id") ?? DestinationID()
        retention = try container.decodeIfPresent("retention") ?? .keepLast(5)
        let type: String = try container.decode("type")
        switch type {
        case "localFolder":
            kind = .localFolder(try container.decode("folder"))
        case "removableVolume":
            kind = .removableVolume(
                volumeUUID: try container.decode("volumeUUID"),
                subfolder: try container.decodeIfPresent("subfolder") ?? "",
                ejectAfterRun: try container.decodeIfPresent("ejectAfterRun") ?? false
            )
        case "networkShare":
            kind = .networkShare(url: try container.decode("url"), username: try container.decodeIfPresent("username"))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: AnyCodingKey("type"), in: container, debugDescription: "Unknown destination type \(type)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(id, for: "id")
        switch kind {
        case .localFolder(let folder):
            try container.encode("localFolder", for: "type")
            try container.encode(folder, for: "folder")
        case .removableVolume(let volumeUUID, let subfolder, let ejectAfterRun):
            try container.encode("removableVolume", for: "type")
            try container.encode(volumeUUID, for: "volumeUUID")
            try container.encode(subfolder, for: "subfolder")
            try container.encode(ejectAfterRun, for: "ejectAfterRun")
        case .networkShare(let url, let username):
            try container.encode("networkShare", for: "type")
            try container.encode(url, for: "url")
            try container.encodeIfPresent(username, for: "username")
        }
        try container.encode(retention, for: "retention")
    }
}
