import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("CollectionResolver – rules")
struct CollectionResolverRuleTests {
    let fixture = ResolverFixture()
    let exports = "/Users/test/Documents/Enpass Exports"

    private func addExports() async {
        await fixture.fileSystem.addFile("\(exports)/Enpass_2026-10-01.json", size: 10, modified: fixture.daysAgo(60))
        await fixture.fileSystem.addFile("\(exports)/Enpass_2026-11-15.json", size: 20, modified: fixture.daysAgo(16))
        await fixture.fileSystem.addFile("\(exports)/Enpass_2026-11-30.json", size: 30, modified: fixture.daysAgo(1))
        await fixture.fileSystem.addFile("\(exports)/Enpass_2026-11-30.csv", size: 40, modified: fixture.daysAgo(2))
        await fixture.fileSystem.addFile("\(exports)/notes.txt", size: 5, modified: fixture.daysAgo(0))
    }

    @Test func newestOneLandsInParentFolder() async throws {
        await addExports()
        let rule = ResolverFixture.rule(
            "~/Documents/Enpass Exports", patterns: ["*.json"], selection: .newest(1), maxAgeDays: 30)
        let result = try await fixture.resolve([ResolverFixture.folder("Password Manager", [rule])])
        #expect(result.targetPaths == ["Password Manager/Enpass_2026-11-30.json"])
        #expect(result.entries.first?.status == .ok)
        #expect(result.entries.first?.nodeID == rule.id)
        #expect(result.issues.isEmpty)
    }

    @Test func severalPatternsAndAllSelection() async throws {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["*.json", "*.CSV"])
        let result = try await fixture.resolve([rule])
        #expect(result.fileCount == 4)
        #expect(result.totalBytes == 100)
    }

    @Test func newestNSortsByDate() async throws {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["Enpass_*"], selection: .newest(2))
        let result = try await fixture.resolve([rule])
        #expect(Set(result.targetPaths) == ["Enpass_2026-11-30.json", "Enpass_2026-11-30.csv"])
    }

    @Test func creationDateSortKey() async throws {
        let folder = "/Users/test/Logs"
        await fixture.fileSystem.addFile(
            "\(folder)/a.log", modified: fixture.daysAgo(1), created: fixture.daysAgo(10))
        await fixture.fileSystem.addFile(
            "\(folder)/b.log", modified: fixture.daysAgo(5), created: fixture.daysAgo(3))
        let byCreation = ResolverFixture.rule(
            "~/Logs", patterns: ["*.log"], selection: .newest(1), sortKey: .creationDate)
        #expect(try await fixture.resolve([byCreation]).targetPaths == ["b.log"])
        let byModification = ResolverFixture.rule("~/Logs", patterns: ["*.log"], selection: .newest(1))
        #expect(try await fixture.resolve([byModification]).targetPaths == ["a.log"])
    }

    @Test func modifiedWithinDays() async throws {
        await addExports()
        let rule = ResolverFixture.rule(
            "~/Documents/Enpass Exports", patterns: ["*.json"], selection: .modifiedWithin(days: 20))
        let result = try await fixture.resolve([rule])
        #expect(result.targetPaths == ["Enpass_2026-11-15.json", "Enpass_2026-11-30.json"])
    }

    @Test func regexPatterns() async throws {
        await addExports()
        let rule = ResolverFixture.rule(
            "~/Documents/Enpass Exports", patterns: [#"^enpass_\d{4}-11-.*\.json$"#], syntax: .regex)
        let result = try await fixture.resolve([rule])
        #expect(result.targetPaths == ["Enpass_2026-11-15.json", "Enpass_2026-11-30.json"])
    }

    @Test func invalidRegexThrows() async {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["(unclosed"], syntax: .regex)
        await #expect(throws: MacselectError.invalidRule(reason: "Rule – “(unclosed”")) {
            _ = try await fixture.resolve([rule])
        }
    }

    @Test func zeroNewestThrows() async {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["*"], selection: .newest(0))
        await #expect(throws: MacselectError.invalidRule(reason: "Rule")) { _ = try await fixture.resolve([rule]) }
    }

    @Test func freshnessWarning() async throws {
        await fixture.fileSystem.addFile("\(exports)/Enpass_2026-10-15.json", size: 1, modified: fixture.daysAgo(47))
        let rule = ResolverFixture.rule(
            "~/Documents/Enpass Exports", patterns: ["*.json"], selection: .newest(1), maxAgeDays: 30)
        let result = try await fixture.resolve([rule])
        #expect(result.entries.first?.status == .stale(days: 47))
        #expect(result.fileCount == 1)
        #expect(
            result.issues == [
                NodeIssue(
                    nodeID: rule.id, status: .stale(days: 47),
                    path: "~/Documents/Enpass Exports/Enpass_2026-10-15.json")
            ])
    }

    @Test func noMatchesIsAnIssue() async throws {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["*.pdf"])
        let result = try await fixture.resolve([rule])
        #expect(result.entries.isEmpty)
        #expect(
            result.issues == [NodeIssue(nodeID: rule.id, status: .noMatches, path: "~/Documents/Enpass Exports")])
    }

    @Test func missingRuleFolder() async throws {
        let rule = ResolverFixture.rule("~/Nowhere", patterns: ["*"])
        let result = try await fixture.resolve([rule])
        #expect(result.issues.map(\.status) == [.missing])
    }

    @Test func unreadableRuleFolder() async throws {
        await fixture.fileSystem.addDirectory("/Users/test/Locked", access: .needsFullDiskAccess)
        fixture.permissions.setFullDiskAccess(false)
        let rule = ResolverFixture.rule("~/Locked", patterns: ["*"])
        let result = try await fixture.resolve([rule])
        #expect(result.issues.map(\.status) == [.needsFullDiskAccess])
    }

    @Test func hiddenFilesOnlyWithDotPattern() async throws {
        await fixture.fileSystem.addFile("/Users/test/Dir/.secret", size: 1)
        await fixture.fileSystem.addFile("/Users/test/Dir/visible", size: 1)
        #expect(try await fixture.resolve([ResolverFixture.rule("~/Dir", patterns: ["*"])]).targetPaths == ["visible"])
        #expect(
            try await fixture.resolve([ResolverFixture.rule("~/Dir", patterns: [".*"])]).targetPaths == [".secret"])
    }

    @Test func recursiveKeepsRelativePathAndHonorsExcludes() async throws {
        await fixture.fileSystem.addFile("/Users/test/Projects/a/notes.md", size: 1)
        await fixture.fileSystem.addFile("/Users/test/Projects/b/c/todo.md", size: 1)
        await fixture.fileSystem.addFile("/Users/test/Projects/node_modules/x/readme.md", size: 1)
        await fixture.fileSystem.addFile("/Users/test/Projects/top.md", size: 1)
        let recursive = ResolverFixture.rule(
            "~/Projects", patterns: ["*.md"], recursive: true, exclude: ["node_modules"])
        let result = try await fixture.resolve([ResolverFixture.folder("Notes", [recursive])])
        #expect(result.targetPaths == ["Notes/a/notes.md", "Notes/b/c/todo.md", "Notes/top.md"])
        let flat = ResolverFixture.rule("~/Projects", patterns: ["*.md"])
        #expect(try await fixture.resolve([flat]).targetPaths == ["top.md"])
    }

    @Test func ruleAtRootWithOriginalPath() async throws {
        await addExports()
        let rule = ResolverFixture.rule("~/Documents/Enpass Exports", patterns: ["*.json"], selection: .newest(1))
        let result = try await fixture.resolve([rule], rootDrop: .originalPath)
        #expect(result.targetPaths == ["Users/test/Documents/Enpass Exports/Enpass_2026-11-30.json"])
    }

    @Test func rootOnlyMatchStaysIncluded() async throws {
        await fixture.fileSystem.addFile("/Library/Prefs/a.plist", size: 2, access: .needsRoot)
        let result = try await fixture.resolve([ResolverFixture.rule("/Library/Prefs", patterns: ["*.plist"])])
        #expect(result.entries.first?.status == .needsRoot)
        #expect(result.needsRoot)
        #expect(result.fileCount == 1)
        #expect(result.issues.isEmpty)
    }
}
