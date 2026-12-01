import Foundation
import MacselectModel

/// Something the coordinator's single timer waits for.
struct DueItem: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// The next occurrence of a schedule trigger.
        case schedule(Schedule)
        /// The "at least every X days" deadline of a share trigger while its share is reachable.
        case shareAge
    }

    var collectionID: CollectionID
    var date: Date
    var kind: Kind
}

extension Duration {
    /// The duration in seconds as `TimeInterval`.
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}
