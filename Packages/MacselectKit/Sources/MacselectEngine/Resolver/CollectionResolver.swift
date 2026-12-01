import Foundation
import MacselectModel
import MacselectPorts
import os

/// Resolves a collection into the concrete files a run would copy right now (concept §4.3, §4.4).
///
/// - Fixed files and folders: folders recursively, without excluded names. A moved item is found again
///   through its bookmark (concept §7.4).
/// - Rules: glob or regular expression, newest n / all / modified within X days, sorted by modification
///   or creation date, optionally recursive. Matches land in the rule's parent folder.
/// - Status per entry, including root-only, Full Disk Access and SIP-protected items, plus freshness
///   warnings for rules with a maximum age; rules without one use the default from the settings
///   (`AppSettings.defaultMaxAgeDays`), read through `defaultMaxAgeDays` on every resolution.
/// - Target paths follow the tree; items and rules at the image root follow `Layout.rootDrop`.
/// - Entries are sorted by target path, component by component. A target path claimed twice is reported
///   as a `PathConflict`, and only the first entry in tree order is kept.
///
/// The last result per collection is reused for `cacheLifetime` while the collection is unchanged, so
/// several views asking at once trigger only one walk. A changed default maximum age is part of the cache
/// key, so it never yields a stale result. Call ``invalidateCache()`` after a file change.
public actor CollectionResolver: CollectionResolving {
    private struct CacheEntry {
        var collection: BackupCollection
        var defaultMaxAgeDays: Int?
        var result: ResolvedCollection
    }

    private let fileSystem: any FileSystemReading
    private let permissions: any PermissionChecking
    private let bookmarks: any BookmarkResolving
    private let clock: any WallClock
    private let home: URL
    private let cacheLifetime: TimeInterval
    private let defaultMaxAgeDays: @Sendable () async -> Int?
    private var cache: [CollectionID: CacheEntry] = [:]
    private let logger = Logger(subsystem: "local.macselect", category: "Engine")

    /// - Parameters:
    ///   - fileSystem: read-only access to the sources.
    ///   - permissions: checks Full Disk Access when an item reports that it needs it.
    ///   - bookmarks: finds moved fixed items again.
    ///   - clock: time source for selections, freshness warnings and the cache.
    ///   - home: the user's home folder (`AppPaths.userHome`), to expand `~`.
    ///   - cacheLifetime: seconds a result stays valid for an unchanged collection; `0` disables the cache.
    ///   - defaultMaxAgeDays: returns the freshness warning in days for rules without their own
    ///     `maxAgeDays` (usually `AppSettings.defaultMaxAgeDays`), or `nil` for none. Asked once per call
    ///     of ``resolve(_:)``; values below `0` are ignored.
    public init(
        fileSystem: any FileSystemReading,
        permissions: any PermissionChecking,
        bookmarks: any BookmarkResolving,
        clock: any WallClock,
        home: URL,
        cacheLifetime: TimeInterval = 2,
        defaultMaxAgeDays: @escaping @Sendable () async -> Int? = { nil }
    ) {
        self.fileSystem = fileSystem
        self.permissions = permissions
        self.bookmarks = bookmarks
        self.clock = clock
        self.home = home
        self.cacheLifetime = cacheLifetime
        self.defaultMaxAgeDays = defaultMaxAgeDays
    }

    /// Resolves `collection`. Throws `invalidRule` for a rule that cannot be evaluated and `cancelled`
    /// when the calling task is cancelled; unreadable or missing sources become entry statuses instead.
    public func resolve(_ collection: BackupCollection) async throws(MacselectError) -> ResolvedCollection {
        let now = clock.now
        let defaultMaxAge = await defaultMaxAgeDays().flatMap { $0 >= 0 ? $0 : nil }
        if let cached = cache[collection.id], cached.collection == collection,
            cached.defaultMaxAgeDays == defaultMaxAge,
            now.timeIntervalSince(cached.result.resolvedAt) < cacheLifetime,
            now >= cached.result.resolvedAt
        {
            return cached.result
        }

        var walk = ResolutionWalk(
            fileSystem: fileSystem, permissions: permissions, bookmarks: bookmarks, home: home,
            rootDrop: collection.layout.rootDrop, now: now, calendar: clock.calendar,
            defaultMaxAgeDays: defaultMaxAge)
        try await walk.walk(collection.tree, prefix: "")

        let deduplicated = ConflictDetector.deduplicate(walk.entries)
        let result = ResolvedCollection(
            collectionID: collection.id,
            resolvedAt: now,
            entries: deduplicated.entries.sorted { Self.precedes($0.targetPath, $1.targetPath) },
            issues: walk.issues,
            conflicts: deduplicated.conflicts)
        if cacheLifetime > 0 {
            cache[collection.id] = CacheEntry(
                collection: collection, defaultMaxAgeDays: defaultMaxAge, result: result)
        }
        logger.debug(
            "Resolved \(result.entries.count, privacy: .public) entries, \(result.issues.count, privacy: .public) issues"
        )
        return result
    }

    /// Forgets all cached results, e.g. after the source files changed.
    public func invalidateCache() {
        cache.removeAll()
    }

    /// Orders target paths component by component, ignoring case first, so a folder comes right before
    /// its contents and the order is the same on every Mac.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        let left = lhs.split(separator: "/", omittingEmptySubsequences: false)
        let right = rhs.split(separator: "/", omittingEmptySubsequences: false)
        for (a, b) in zip(left, right) where a != b {
            let foldedA = a.lowercased()
            let foldedB = b.lowercased()
            return foldedA != foldedB ? foldedA < foldedB : a < b
        }
        return left.count < right.count
    }
}
