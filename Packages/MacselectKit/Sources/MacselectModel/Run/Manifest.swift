import Foundation

/// `_macselect/manifest.json` inside every image (concept §4.5): what is in it and where it came from.
public struct Manifest: Hashable, Sendable, Codable {
    public static let currentSchemaVersion = 1
    /// Folder inside the image holding manifest and README.
    public static let folderName = "_macselect"
    public static let fileName = "manifest.json"

    public var schemaVersion: Int
    public var collectionID: CollectionID
    public var collectionName: String
    public var runID: RunID
    public var createdAt: Date
    public var hostName: String
    public var appVersion: String
    public var password: PasswordStamp
    public var entries: [ManifestEntry]

    public init(
        collectionID: CollectionID,
        collectionName: String,
        runID: RunID,
        createdAt: Date,
        hostName: String,
        appVersion: String,
        password: PasswordStamp,
        entries: [ManifestEntry]
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.collectionID = collectionID
        self.collectionName = collectionName
        self.runID = runID
        self.createdAt = createdAt
        self.hostName = hostName
        self.appVersion = appVersion
        self.password = password
        self.entries = entries
    }
}

/// One file in the manifest.
public struct ManifestEntry: Hashable, Sendable, Codable {
    /// Path inside the image.
    public var targetPath: String
    /// Original path on the Mac, abbreviated with `~`.
    public var originalPath: String
    public var size: Int64
    /// Lowercase hex SHA-256.
    public var sha256: String
    public var modificationDate: Date?

    public init(targetPath: String, originalPath: String, size: Int64, sha256: String, modificationDate: Date?) {
        self.targetPath = targetPath
        self.originalPath = originalPath
        self.size = size
        self.sha256 = sha256
        self.modificationDate = modificationDate
    }
}
