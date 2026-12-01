import Foundation
import MacselectTestSupport
import Testing

@Suite("TestLedger")
struct TestLedgerTests {
    private struct Entry: Decodable, Hashable {
        var kind: String
        var identifier: String
        var path: String
    }

    private func entries(in ledger: URL) throws -> [Entry] {
        let text = try String(contentsOf: ledger, encoding: .utf8)
        return try text.split(separator: "\n").map { line in
            try JSONDecoder().decode(Entry.self, from: Data(line.utf8))
        }
    }

    @Test func concurrentAppendsKeepEveryLine() async throws {
        try await TestDirectory.with { directory in
            let ledger = directory.appending(path: "test.ledger")
            let count = 400
            try await withThrowingTaskGroup { group in
                for index in 0..<count {
                    group.addTask {
                        try TestLedger.append(
                            kind: index.isMultiple(of: 2) ? .file : .keychainGenericPassword,
                            identifier: "macselect-test-\(index)",
                            path: directory.appending(path: "item-\(index)"), to: ledger)
                    }
                }
                try await group.waitForAll()
            }

            let recorded = try entries(in: ledger)
            #expect(recorded.count == count)
            #expect(Set(recorded.map(\.identifier)) == Set((0..<count).map { "macselect-test-\($0)" }))
        }
    }

    @Test func createsTheLedgerPrivateAndAppendsInOrder() async throws {
        try await TestDirectory.with { directory in
            let ledger = directory.appending(path: "nested.ledger")
            try TestLedger.append(
                kind: .image, identifier: "macselect-test-a", path: URL(filePath: "/tmp/a"), to: ledger)
            try TestLedger.append(kind: .keychainInternetPassword, identifier: "p/u@smb://h/s", path: nil, to: ledger)

            #expect(
                try entries(in: ledger) == [
                    Entry(kind: "image", identifier: "macselect-test-a", path: "/tmp/a"),
                    Entry(kind: "keychain-internet-password", identifier: "p/u@smb://h/s", path: ""),
                ])
            let attributes = try FileManager.default.attributesOfItem(atPath: ledger.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        }
    }

    @Test func missingFolderIsReported() async throws {
        try await TestDirectory.with { directory in
            let ledger = directory.appending(path: "missing/test.ledger")
            #expect(throws: TestLedger.RecordingError.self) {
                try TestLedger.append(kind: .file, identifier: "x", path: nil, to: ledger)
            }
        }
    }

    @Test func kindsMatchTheCleanupScript() {
        #expect(
            TestLedger.Kind.allCases.map(\.rawValue) == [
                "image", "file", "directory", "mount", "volume", "keychain-generic-password",
                "keychain-internet-password", "launchd", "login-item", "app",
            ])
    }
}
