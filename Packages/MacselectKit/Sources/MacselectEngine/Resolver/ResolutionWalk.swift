import Foundation
import MacselectModel
import MacselectPorts

/// One pass over a collection's target tree. Collects entries in tree order and the issues per node.
/// Created fresh for every resolution, so nothing is shared between calls.
struct ResolutionWalk {
    let fileSystem: any FileSystemReading
    let permissions: any PermissionChecking
    let bookmarks: any BookmarkResolving
    let home: URL
    let rootDrop: Layout.RootDrop
    let now: Date
    let calendar: Calendar
    let defaultMaxAgeDays: Int?

    private(set) var entries: [ResolvedEntry] = []
    private(set) var issues: [NodeIssue] = []
    private var reportedIssues: Set<IssueKey> = []
    private var fullDiskAccess: Bool?

    private struct IssueKey: Hashable {
        var nodeID: NodeID
        var status: EntryStatus
    }

    init(
        fileSystem: any FileSystemReading, permissions: any PermissionChecking, bookmarks: any BookmarkResolving,
        home: URL, rootDrop: Layout.RootDrop, now: Date, calendar: Calendar, defaultMaxAgeDays: Int? = nil
    ) {
        self.fileSystem = fileSystem
        self.permissions = permissions
        self.bookmarks = bookmarks
        self.home = home
        self.rootDrop = rootDrop
        self.now = now
        self.calendar = calendar
        self.defaultMaxAgeDays = defaultMaxAgeDays
    }

    /// Walks `nodes`; `prefix` is the target path of the folder they live in (empty for the image root).
    mutating func walk(_ nodes: [TreeNode], prefix: String) async throws(MacselectError) {
        for node in nodes {
            if Task.isCancelled { throw .cancelled }
            switch node {
            case .folder(let folder):
                try await walk(folder.children, prefix: ResolverPath.join(prefix, folder.name))
            case .item(let item):
                try await resolveItem(item, prefix: prefix)
            case .rule(let rule):
                try await resolveRule(rule, prefix: prefix)
            }
        }
    }

    // MARK: Fixed items

    private mutating func resolveItem(_ node: ItemNode, prefix: String) async throws(MacselectError) {
        let storedURL = node.source.resolvedURL(home: home)
        let target =
            prefix.isEmpty && rootDrop == .originalPath
            ? ResolverPath.join(ResolverPath.originalParent(of: storedURL), node.targetName)
            : ResolverPath.join(prefix, node.targetName)
        let located: FileItem
        var wasMoved = false
        switch try await locate(node, at: storedURL) {
        case .found(let item):
            located = item
        case .moved(let item):
            located = item
            wasMoved = true
        case .unavailable(let status):
            append(node.id, url: storedURL, target: target, item: nil, status: status)
            return
        }
        var itemStatus = await status(for: located.access)
        if wasMoved {
            // Not a warning, so it is reported explicitly: the UI offers "Moved – accept?".
            report(node.id, status: .moved, url: located.url)
            if itemStatus == .ok { itemStatus = .moved }
        }
        append(node.id, url: located.url, target: target, item: located, status: itemStatus)
        guard located.isDirectory, itemStatus.isIncluded else { return }

        let children: [FileItem]
        do {
            children = try await fileSystem.subtree(at: located.url, excluding: node.exclude)
        } catch {
            let failure = try Self.status(for: error)
            entries[entries.count - 1].status = failure
            report(node.id, status: failure, url: located.url)
            return
        }
        for child in children {
            if Task.isCancelled { throw .cancelled }
            guard let relative = ResolverPath.relative(child.url, to: located.url) else { continue }
            let childStatus = await status(for: child.access)
            append(
                node.id, url: child.url, target: ResolverPath.join(target, relative), item: child, status: childStatus)
        }
    }

    private enum Location {
        case found(FileItem)
        /// Found through the bookmark at a path other than the stored one.
        case moved(FileItem)
        case unavailable(EntryStatus)
    }

    /// Finds the item at its stored path, or where its bookmark says it moved to (concept §7.4).
    private func locate(_ node: ItemNode, at storedURL: URL) async throws(MacselectError) -> Location {
        do {
            return .found(try await fileSystem.item(at: storedURL))
        } catch {
            guard case .sourceMissing = error else { return .unavailable(try Self.status(for: error)) }
        }
        guard let bookmark = node.source.bookmark,
            let resolution = try? await bookmarks.resolveBookmark(bookmark),
            ResolverPath.normalized(resolution.url) != ResolverPath.normalized(storedURL),
            let moved = try? await fileSystem.item(at: resolution.url)
        else { return .unavailable(.missing) }
        return .moved(moved)
    }

    // MARK: Rules

    private mutating func resolveRule(_ node: RuleNode, prefix: String) async throws(MacselectError) {
        let rule = node.rule
        let folderURL = rule.source.resolvedURL(home: home)
        let parentTarget =
            prefix.isEmpty && rootDrop == .originalPath ? ResolverPath.originalPath(of: folderURL) : prefix

        let candidates: [FileItem]
        do {
            let folder = try await fileSystem.item(at: folderURL)
            let folderStatus = await status(for: folder.access)
            guard folderStatus == .ok || folderStatus == .needsRoot, folder.isDirectory else {
                report(node.id, status: folder.isDirectory ? folderStatus : .missing, url: folderURL)
                return
            }
            candidates =
                rule.recursive
                ? try await fileSystem.subtree(at: folderURL, excluding: rule.exclude)
                : try await fileSystem.contentsOfDirectory(at: folderURL, includeHidden: true)
        } catch {
            report(node.id, status: try Self.status(for: error), url: folderURL)
            return
        }

        let evaluator = RuleEvaluator(
            rule: rule, label: node.label, now: now, calendar: calendar, defaultMaxAgeDays: defaultMaxAgeDays)
        let outcome = try evaluator.evaluate(candidates)
        guard let newest = outcome.selected.first else {
            report(node.id, status: .noMatches, url: folderURL)
            return
        }
        if let days = outcome.staleDays { report(node.id, status: .stale(days: days), url: newest.url) }
        for file in outcome.selected {
            let relative = rule.recursive ? (ResolverPath.relative(file.url, to: folderURL) ?? file.name) : file.name
            var fileStatus = await status(for: file.access)
            if fileStatus == .ok, let days = outcome.staleDays { fileStatus = .stale(days: days) }
            append(
                node.id, url: file.url, target: ResolverPath.join(parentTarget, relative), item: file,
                status: fileStatus)
        }
    }

    // MARK: Status

    private mutating func status(for access: FileAccess) async -> EntryStatus {
        guard access == .needsFullDiskAccess else { return access.entryStatus }
        // With Full Disk Access already granted, the item is blocked for another reason.
        if fullDiskAccess == nil { fullDiskAccess = await permissions.hasFullDiskAccess() }
        return fullDiskAccess == true ? .noAccess : .needsFullDiskAccess
    }

    /// Maps a read error to a preview status; errors that are not about the source are rethrown.
    private static func status(for error: MacselectError) throws(MacselectError) -> EntryStatus {
        switch error {
        case .sourceMissing: .missing
        case .accessDenied, .readFailed: .noAccess
        case .fullDiskAccessRequired: .needsFullDiskAccess
        case .systemProtected: .systemProtected
        default: throw error
        }
    }

    // MARK: Recording

    private mutating func append(
        _ nodeID: NodeID, url: URL, target: String, item: FileItem?, status: EntryStatus
    ) {
        entries.append(
            ResolvedEntry(
                nodeID: nodeID, sourceURL: url, targetPath: target, isDirectory: item?.isDirectory ?? false,
                size: item.map { $0.isDirectory ? 0 : $0.size } ?? 0, modificationDate: item?.modificationDate,
                status: status))
        if status.isWarning { report(nodeID, status: status, url: url) }
    }

    /// Records one issue per node and status, so a folder with many unreadable files yields one line.
    private mutating func report(_ nodeID: NodeID, status: EntryStatus, url: URL) {
        let key = IssueKey(nodeID: nodeID, status: status)
        guard reportedIssues.insert(key).inserted else { return }
        let path = HomeDirectoryPath.abbreviate(
            ResolverPath.normalized(url), home: ResolverPath.normalized(home))
        issues.append(NodeIssue(nodeID: nodeID, status: status, path: path))
    }
}
