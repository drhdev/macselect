import Foundation
import Testing

@testable import MacselectModel

@Suite("Manifest coding")
struct ManifestCodingTests {
    static func sample(entries: Int = 2) -> Manifest {
        Manifest(
            collectionID: CollectionID(), collectionName: "Enpass", runID: RunID(),
            createdAt: Date(timeIntervalSince1970: 1_796_000_000.25), hostName: "TestMac", appVersion: "1.0",
            password: PasswordStamp(ref: .default, version: 2),
            entries: (0..<entries).map {
                ManifestEntry(
                    targetPath: "Vault/file-\($0).enpassbackup", originalPath: "~/Documents/file-\($0)", size: 1_024,
                    sha256: String(repeating: "a", count: 64),
                    modificationDate: Date(timeIntervalSince1970: 1_790_000_000))
            })
    }

    @Test("Encoding and decoding round-trips, fractional seconds included")
    func roundTrip() throws {
        let manifest = Self.sample()
        let data = try ManifestCoding.encode(manifest)
        #expect(try ManifestCoding.decode(data) == manifest)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("\"targetPath\" : \"Vault/file-0.enpassbackup\""))
        #expect(text.contains(".250Z\""))
    }

    @Test("Dates without fractional seconds are accepted")
    func plainDates() throws {
        let data = try ManifestCoding.encode(Self.sample(entries: 0))
        let text = try #require(String(data: data, encoding: .utf8)).replacingOccurrences(of: ".250Z", with: "Z")
        let decoded = try ManifestCoding.decode(Data(text.utf8))
        #expect(decoded.createdAt == Date(timeIntervalSince1970: 1_796_000_000))
    }

    @Test("A manifest of a newer macselect is rejected, garbage is a read error with the given path")
    func rejectsNewerSchema() throws {
        var manifest = Self.sample()
        manifest.schemaVersion = Manifest.currentSchemaVersion + 1
        let data = try ManifestCoding.encode(manifest)
        #expect(throws: MacselectError.unsupportedSchemaVersion(Manifest.currentSchemaVersion + 1)) {
            try ManifestCoding.decode(data)
        }
        #expect {
            try ManifestCoding.decode(Data("not json".utf8), path: "/Volumes/X/manifest.json")
        } throws: { error in
            guard case .readFailed(let path, _) = error as? MacselectError else { return false }
            return path == "/Volumes/X/manifest.json"
        }
    }
}
