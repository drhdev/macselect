import Foundation
import MacselectModel

/// Which triggers the collections have, grouped by what has to be observed. Pure logic.
///
/// The coordinator derives from it which observations it needs: only volume UUIDs, hosts and system events
/// that a trigger actually refers to are observed (CLAUDE.md 3a).
struct TriggerPlan: Equatable, Sendable {
    /// Schedule triggers per collection.
    private(set) var schedules: [CollectionID: [Schedule]] = [:]
    /// Collections per normalized volume UUID.
    private(set) var volumeTriggers: [String: [CollectionID]] = [:]
    /// Collections per normalized host of their network share destinations, for share triggers only.
    private(set) var shareHosts: [String: [CollectionID]] = [:]
    /// Smallest "at least every X days" per collection with a share trigger and a network share destination.
    private(set) var shareMaxAgeDays: [CollectionID: Int] = [:]
    /// Collections with an "at login" trigger, in collection order.
    private(set) var loginCollections: [CollectionID] = []

    init(collections: [BackupCollection]) {
        for collection in collections {
            add(collection)
        }
    }

    /// Schedules and login triggers need wake, session and clock events.
    var needsSystemEvents: Bool { !schedules.isEmpty || !loginCollections.isEmpty }

    /// Hosts the given collection's share trigger depends on.
    func hosts(for collection: CollectionID) -> [String] {
        shareHosts.filter { $0.value.contains(collection) }.map(\.key)
    }

    /// Volume UUIDs compare case-insensitively and without surrounding whitespace.
    static func normalizedVolumeUUID(_ uuid: String) -> String {
        uuid.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    /// Host of a network share URL, lowercased; `nil` if the URL has none.
    static func normalizedHost(of url: URL) -> String? {
        guard let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        return host
    }

    // MARK: Private

    private mutating func add(_ collection: BackupCollection) {
        let id = collection.id
        var maxAgeDays: Int?
        for trigger in collection.triggers {
            switch trigger {
            case .manual:
                break
            case .schedule(let schedule):
                schedules[id, default: []].append(schedule)
            case .volumeMount(let volumeUUID):
                let key = Self.normalizedVolumeUUID(volumeUUID)
                guard !key.isEmpty, !(volumeTriggers[key]?.contains(id) ?? false) else { continue }
                volumeTriggers[key, default: []].append(id)
            case .shareReachable(let days):
                maxAgeDays = min(maxAgeDays ?? max(days, 0), max(days, 0))
            case .atLogin:
                if !loginCollections.contains(id) { loginCollections.append(id) }
            }
        }
        guard let maxAgeDays else { return }
        let hosts = collection.destinations.compactMap { destination -> String? in
            guard case .networkShare(let url, _) = destination.kind else { return nil }
            return Self.normalizedHost(of: url)
        }
        guard !hosts.isEmpty else { return }
        shareMaxAgeDays[id] = maxAgeDays
        for host in Set(hosts) {
            shareHosts[host, default: []].append(id)
        }
    }
}
