import MacselectModel

/// A user notification about a run (concept §4.7).
public struct UserNotice: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case success, warning, error
    }

    public var kind: Kind
    public var title: String
    public var body: String
    public var collectionID: CollectionID?

    public init(kind: Kind, title: String, body: String, collectionID: CollectionID? = nil) {
        self.kind = kind
        self.title = title
        self.body = body
        self.collectionID = collectionID
    }
}

/// Posts notifications via UserNotifications. Implemented by C1.
public protocol Notifying: Sendable {
    /// Asks only when the user enables notifications, not at launch.
    func requestAuthorization() async -> Bool
    func post(_ notice: UserNotice) async
}
