/// App-wide settings, stored in `settings.json` under `AppPaths` (never `UserDefaults`).
public struct AppSettings: Hashable, Sendable, Codable {
    public enum SplitOrientation: String, Hashable, Sendable, Codable {
        case sideBySide
        case stacked
    }

    public struct Notifications: Hashable, Sendable, Codable {
        public var onSuccess: Bool
        public var onWarning: Bool
        public var onError: Bool

        public init(onSuccess: Bool = true, onWarning: Bool = true, onError: Bool = true) {
            self.onSuccess = onSuccess
            self.onWarning = onWarning
            self.onError = onError
        }
    }

    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    /// Version of the default password in the keychain; increases when it is changed.
    public var defaultPasswordVersion: Int
    public var notifications: Notifications
    public var splitOrientation: SplitOrientation
    public var showHiddenFiles: Bool
    public var onboardingCompleted: Bool
    /// Freshness warning used when a rule has no `maxAgeDays` of its own.
    public var defaultMaxAgeDays: Int?

    public init(
        defaultPasswordVersion: Int = 0,
        notifications: Notifications = Notifications(),
        splitOrientation: SplitOrientation = .sideBySide,
        showHiddenFiles: Bool = false,
        onboardingCompleted: Bool = false,
        defaultMaxAgeDays: Int? = nil
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.defaultPasswordVersion = defaultPasswordVersion
        self.notifications = notifications
        self.splitOrientation = splitOrientation
        self.showHiddenFiles = showHiddenFiles
        self.onboardingCompleted = onboardingCompleted
        self.defaultMaxAgeDays = defaultMaxAgeDays
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        schemaVersion = Self.currentSchemaVersion
        defaultPasswordVersion = try container.decodeIfPresent("defaultPasswordVersion") ?? 0
        notifications = try container.decodeIfPresent("notifications") ?? Notifications()
        splitOrientation = try container.decodeIfPresent("splitOrientation") ?? .sideBySide
        showHiddenFiles = try container.decodeIfPresent("showHiddenFiles") ?? false
        onboardingCompleted = try container.decodeIfPresent("onboardingCompleted") ?? false
        defaultMaxAgeDays = try container.decodeIfPresent("defaultMaxAgeDays")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(schemaVersion, for: "schemaVersion")
        try container.encode(defaultPasswordVersion, for: "defaultPasswordVersion")
        try container.encode(notifications, for: "notifications")
        try container.encode(splitOrientation, for: "splitOrientation")
        try container.encode(showHiddenFiles, for: "showHiddenFiles")
        try container.encode(onboardingCompleted, for: "onboardingCompleted")
        try container.encodeIfPresent(defaultMaxAgeDays, for: "defaultMaxAgeDays")
    }
}
