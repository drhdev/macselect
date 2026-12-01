/// What a run does with a collection. Version 1.0 knows only the encrypted DMG (concept §4.5, §12.2).
public struct Action: Hashable, Sendable, Codable {
    /// Extensible for later phases (certificate encryption, ZIP, rsync).
    public enum ActionType: String, Hashable, Sendable, Codable {
        case encryptedDMG
    }

    public enum Mode: String, Hashable, Sendable, Codable {
        /// A new compressed, read-only DMG per run.
        case newImageEachRun
        /// One encrypted sparsebundle at the destination, updated incrementally.
        case continuousSparsebundle
    }

    public enum Compression: String, Hashable, Sendable, Codable {
        /// LZFSE unless the content is mostly already compressed.
        case automatic
        case on
        case off
    }

    public enum Verification: String, Hashable, Sendable, Codable {
        case off
        /// `hdiutil verify` only.
        case quick
        /// `hdiutil verify` plus comparing the manifest checksums.
        case full
    }

    public static let defaultFileNameTemplate = "{collection}_{date:yyyy-MM-dd_HH-mm}.dmg"

    public var type: ActionType
    public var mode: Mode
    /// Continuous mode only: additionally write a full DMG every N weeks.
    public var fullImageEveryWeeks: Int?
    public var fileNameTemplate: String
    public var compression: Compression
    public var verification: Verification
    public var password: PasswordRef
    public var askPasswordEachRun: Bool

    public init(
        type: ActionType = .encryptedDMG,
        mode: Mode = .newImageEachRun,
        fullImageEveryWeeks: Int? = nil,
        fileNameTemplate: String = Action.defaultFileNameTemplate,
        compression: Compression = .automatic,
        verification: Verification = .full,
        password: PasswordRef = .default,
        askPasswordEachRun: Bool = false
    ) {
        self.type = type
        self.mode = mode
        self.fullImageEveryWeeks = fullImageEveryWeeks
        self.fileNameTemplate = fileNameTemplate
        self.compression = compression
        self.verification = verification
        self.password = password
        self.askPasswordEachRun = askPasswordEachRun
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        type = try container.decodeIfPresent("type") ?? .encryptedDMG
        mode = try container.decodeIfPresent("mode") ?? .newImageEachRun
        fullImageEveryWeeks = try container.decodeIfPresent("fullImageEveryWeeks")
        fileNameTemplate = try container.decodeIfPresent("fileNameTemplate") ?? Action.defaultFileNameTemplate
        compression = try container.decodeIfPresent("compression") ?? .automatic
        verification = try container.decodeIfPresent("verify") ?? .full
        password = try container.decodeIfPresent("password") ?? .default
        askPasswordEachRun = try container.decodeIfPresent("askPasswordEachRun") ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(type, for: "type")
        try container.encode(mode, for: "mode")
        try container.encodeIfPresent(fullImageEveryWeeks, for: "fullImageEveryWeeks")
        try container.encode(fileNameTemplate, for: "fileNameTemplate")
        try container.encode(compression, for: "compression")
        try container.encode(verification, for: "verify")
        try container.encode(password, for: "password")
        try container.encode(askPasswordEachRun, for: "askPasswordEachRun")
    }
}
