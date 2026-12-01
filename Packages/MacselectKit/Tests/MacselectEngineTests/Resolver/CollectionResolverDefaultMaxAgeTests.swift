import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

/// Holds a settings value that a test changes between two resolutions.
private actor DefaultMaxAgeSetting {
    private(set) var value: Int?
    private(set) var reads = 0

    init(_ value: Int?) { self.value = value }

    func set(_ newValue: Int?) { value = newValue }

    func read() -> Int? {
        reads += 1
        return value
    }
}

@Suite("CollectionResolver – default maximum age")
struct CollectionResolverDefaultMaxAgeTests {
    let fixture = ResolverFixture()
    let folder = "/Users/test/Exports"

    private func addExport(daysAgo: Double) async {
        await fixture.fileSystem.addFile("\(folder)/export.json", size: 1, modified: fixture.daysAgo(daysAgo))
    }

    private func rule(maxAgeDays: Int? = nil) -> TreeNode {
        ResolverFixture.rule("~/Exports", patterns: ["*.json"], selection: .newest(1), maxAgeDays: maxAgeDays)
    }

    @Test func ruleWithoutOwnMaximumUsesTheDefault() async throws {
        await addExport(daysAgo: 20)
        let node = rule()
        let result = try await fixture.resolver(defaultMaxAgeDays: { 14 })
            .resolve(ResolverFixture.collection([node]))
        #expect(result.entries.first?.status == .stale(days: 20))
        #expect(result.issues.map(\.status) == [.stale(days: 20)])
        #expect(result.issues.first?.nodeID == node.id)
    }

    @Test func freshFileStaysOkWithTheDefault() async throws {
        await addExport(daysAgo: 3)
        let result = try await fixture.resolver(defaultMaxAgeDays: { 14 })
            .resolve(ResolverFixture.collection([rule()]))
        #expect(result.entries.first?.status == .ok)
        #expect(result.issues.isEmpty)
    }

    @Test func ageEqualToTheDefaultIsNotStale() async throws {
        await addExport(daysAgo: 14)
        let result = try await fixture.resolver(defaultMaxAgeDays: { 14 })
            .resolve(ResolverFixture.collection([rule()]))
        #expect(result.entries.first?.status == .ok)
    }

    @Test func ownMaximumWinsOverTheDefault() async throws {
        await addExport(daysAgo: 20)
        let lenient = try await fixture.resolver(defaultMaxAgeDays: { 7 })
            .resolve(ResolverFixture.collection([rule(maxAgeDays: 30)]))
        #expect(lenient.entries.first?.status == .ok)

        let strict = try await fixture.resolver(defaultMaxAgeDays: { 60 })
            .resolve(ResolverFixture.collection([rule(maxAgeDays: 10)]))
        #expect(strict.entries.first?.status == .stale(days: 20))
    }

    @Test func noDefaultMeansNoWarning() async throws {
        await addExport(daysAgo: 400)
        let result = try await fixture.resolver().resolve(ResolverFixture.collection([rule()]))
        #expect(result.entries.first?.status == .ok)
        #expect(result.issues.isEmpty)
    }

    @Test func negativeDefaultIsIgnored() async throws {
        await addExport(daysAgo: 5)
        let result = try await fixture.resolver(defaultMaxAgeDays: { -1 })
            .resolve(ResolverFixture.collection([rule()]))
        #expect(result.entries.first?.status == .ok)
    }

    @Test func fixedItemsAreNotAffectedByTheDefault() async throws {
        await fixture.fileSystem.addFile("/Users/test/old.txt", size: 1, modified: fixture.daysAgo(100))
        let result = try await fixture.resolver(defaultMaxAgeDays: { 1 })
            .resolve(ResolverFixture.collection([ResolverFixture.item("~/old.txt")]))
        #expect(result.entries.first?.status == .ok)
    }

    @Test func changedDefaultBypassesTheCache() async throws {
        await addExport(daysAgo: 20)
        let setting = DefaultMaxAgeSetting(nil)
        let resolver = fixture.resolver(cacheLifetime: 60, defaultMaxAgeDays: { await setting.read() })
        let collection = ResolverFixture.collection([rule()])

        #expect(try await resolver.resolve(collection).entries.first?.status == .ok)
        await setting.set(14)
        #expect(try await resolver.resolve(collection).entries.first?.status == .stale(days: 20))
        await setting.set(30)
        #expect(try await resolver.resolve(collection).entries.first?.status == .ok)
        #expect(await setting.reads == 3)
    }

    @Test func unchangedDefaultKeepsUsingTheCache() async throws {
        await addExport(daysAgo: 20)
        let resolver = fixture.resolver(cacheLifetime: 60, defaultMaxAgeDays: { 14 })
        let collection = ResolverFixture.collection([rule()])
        let first = try await resolver.resolve(collection)
        await addExport(daysAgo: 1)
        #expect(try await resolver.resolve(collection) == first)
    }
}
