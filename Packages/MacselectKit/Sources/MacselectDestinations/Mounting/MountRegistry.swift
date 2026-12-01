import Foundation

/// Remembers which volumes are in use by sessions and which of them macselect mounted itself.
///
/// Shares and drives that were already mounted stay mounted; volumes macselect mounted are unmounted when the
/// last session using them is released (concept §7.5).
actor MountRegistry {
    struct Entry: Equatable, Sendable {
        var mountedByMacselect: Bool
        var users: Int
    }

    /// What `checkOut` tells the caller about the volume.
    enum Disposal: Equatable, Sendable {
        /// Other sessions still use it; leave it alone.
        case stillInUse
        /// The last session is done. `mountedByMacselect` says whether macselect must unmount it.
        case lastUserDone(mountedByMacselect: Bool)
    }

    private var entries: [String: Entry] = [:]

    init() {}

    /// Records one more user of `mountPoint`. An existing entry keeps its ownership, so a second session can
    /// never turn a volume macselect mounted into a foreign one or the other way round.
    func checkIn(_ mountPoint: URL, mountedByMacselect: Bool) {
        let key = Self.key(mountPoint)
        if var entry = entries[key] {
            entry.users += 1
            entries[key] = entry
        } else {
            entries[key] = Entry(mountedByMacselect: mountedByMacselect, users: 1)
        }
    }

    /// Records that one user is done.
    func checkOut(_ mountPoint: URL) -> Disposal {
        let key = Self.key(mountPoint)
        guard var entry = entries[key] else { return .lastUserDone(mountedByMacselect: false) }
        entry.users -= 1
        if entry.users > 0 {
            entries[key] = entry
            return .stillInUse
        }
        entries.removeValue(forKey: key)
        return .lastUserDone(mountedByMacselect: entry.mountedByMacselect)
    }

    /// Whether macselect mounted `mountPoint` and still tracks it.
    func isMountedByMacselect(_ mountPoint: URL) -> Bool {
        entries[Self.key(mountPoint)]?.mountedByMacselect ?? false
    }

    /// Number of sessions using `mountPoint`.
    func users(of mountPoint: URL) -> Int {
        entries[Self.key(mountPoint)]?.users ?? 0
    }

    private static func key(_ url: URL) -> String {
        DestinationPath.normalizedPath(url)
    }
}
