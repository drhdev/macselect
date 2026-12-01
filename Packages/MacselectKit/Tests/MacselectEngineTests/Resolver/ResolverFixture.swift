import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

@testable import MacselectEngine

/// Fakes and helpers shared by the resolver tests. Everything lives in memory.
struct ResolverFixture {
    static let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    let fileSystem = InMemoryFileSystem()
    let permissions = FakePermissionChecker()
    let bookmarks = FakeBookmarkResolver()
    let clock = ManualClock()

    func resolver(
        cacheLifetime: TimeInterval = 0, defaultMaxAgeDays: @escaping @Sendable () async -> Int? = { nil }
    ) -> CollectionResolver {
        CollectionResolver(
            fileSystem: fileSystem, permissions: permissions, bookmarks: bookmarks, clock: clock,
            home: Self.home, cacheLifetime: cacheLifetime, defaultMaxAgeDays: defaultMaxAgeDays)
    }

    func resolve(_ tree: [TreeNode], rootDrop: Layout.RootDrop = .flat) async throws -> ResolvedCollection {
        try await resolver().resolve(Self.collection(tree, rootDrop: rootDrop))
    }

    func daysAgo(_ days: Double) -> Date {
        clock.now.addingTimeInterval(-days * 86_400)
    }

    static func collection(_ tree: [TreeNode], rootDrop: Layout.RootDrop = .flat) -> BackupCollection {
        BackupCollection(
            id: CollectionID(UUID(uuidString: "00000000-0000-4000-8000-000000000001") ?? UUID()),
            name: "Test", layout: Layout(rootDrop: rootDrop), tree: tree)
    }

    static func item(_ path: String, exclude: [ExcludePattern] = [], rename: String? = nil, bookmark: Data? = nil)
        -> TreeNode
    {
        .item(ItemNode(source: SourceRef(path: path, bookmark: bookmark), exclude: exclude, rename: rename))
    }

    static func rule(
        _ folder: String, patterns: [String], syntax: Rule.PatternSyntax = .glob, selection: Rule.Selection = .all,
        sortKey: Rule.SortKey = .modificationDate, recursive: Bool = false, maxAgeDays: Int? = nil,
        exclude: [ExcludePattern] = [], label: String = "Rule"
    ) -> TreeNode {
        .rule(
            RuleNode(
                label: label,
                rule: Rule(
                    source: SourceRef(path: folder), patterns: patterns, syntax: syntax, selection: selection,
                    sortKey: sortKey, recursive: recursive, maxAgeDays: maxAgeDays, exclude: exclude)))
    }

    static func folder(_ name: String, _ children: [TreeNode]) -> TreeNode {
        .folder(FolderNode(name: name, children: children))
    }
}

extension ResolvedCollection {
    var targetPaths: [String] { entries.map(\.targetPath) }

    func entry(_ targetPath: String) -> ResolvedEntry? {
        entries.first { $0.targetPath == targetPath }
    }
}
