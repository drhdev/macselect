import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("Manifest, README and image layout")
struct ManifestTests {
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
        let data = try ManifestCoder.encode(manifest)
        #expect(try ManifestCoder.decode(data) == manifest)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("\"targetPath\" : \"Vault/file-0.enpassbackup\""))
    }

    @Test("Dates without fractional seconds are accepted")
    func plainDates() throws {
        let data = try ManifestCoder.encode(Self.sample(entries: 0))
        let text = try #require(String(data: data, encoding: .utf8)).replacingOccurrences(of: ".250Z", with: "Z")
        let decoded = try ManifestCoder.decode(Data(text.utf8))
        #expect(decoded.createdAt == Date(timeIntervalSince1970: 1_796_000_000))
    }

    @Test("A manifest of a newer macselect is rejected, garbage is a read error")
    func rejectsNewerSchema() throws {
        var manifest = Self.sample()
        manifest.schemaVersion = Manifest.currentSchemaVersion + 1
        let data = try ManifestCoder.encode(manifest)
        #expect(throws: MacselectError.unsupportedSchemaVersion(Manifest.currentSchemaVersion + 1)) {
            try ManifestCoder.decode(data)
        }
        #expect {
            try ManifestCoder.decode(Data("not json".utf8))
        } throws: { error in
            guard case .readFailed = error as? MacselectError else { return false }
            return true
        }
    }

    @Test("The README explains the image in plain text")
    func readme() {
        let text = ReadmeRenderer.render(Self.sample())
        #expect(text.contains("Enpass"))
        #expect(text.contains("TestMac"))
        #expect(text.contains("2"))
        #expect(!text.contains("{"))
    }

    @Test("Manifest and README are written into the metadata folder and read back")
    func store() async throws {
        let fileSystem = InMemoryFileSystem()
        let store = ManifestStore(fileWriter: fileSystem)
        let root = URL(filePath: "/Volumes/Image", directoryHint: .isDirectory)
        let manifest = Self.sample()

        try await store.write(manifest, into: root)

        #expect(await store.read(in: root) == manifest)
        #expect(await fileSystem.itemExists(at: URL(filePath: "/Volumes/Image/_macselect/manifest.json")))
        #expect(await fileSystem.itemExists(at: URL(filePath: "/Volumes/Image/_macselect/README.txt")))
        #expect(await store.read(in: URL(filePath: "/Volumes/Other")) == nil)
    }

    @Test("Target paths stay inside the image", arguments: ["", "/etc/passwd", "..", "a/../../b", "./a"])
    func rejectsEscapingPaths(path: String) {
        #expect(throws: MacselectError.self) {
            try ImageLayout.url(for: path, in: URL(filePath: "/Volumes/Image", directoryHint: .isDirectory))
        }
    }

    @Test("Valid target paths resolve below the mount point")
    func validPaths() throws {
        let root = URL(filePath: "/Volumes/Image", directoryHint: .isDirectory)
        #expect(
            try ImageLayout.url(for: "Docs/a b.txt", in: root).path(percentEncoded: false)
                == "/Volumes/Image/Docs/a b.txt")
        #expect(ImageLayout.parentPath(of: "Docs/Sub/a.txt") == "Docs/Sub")
        #expect(ImageLayout.parentPath(of: "a.txt") == nil)
    }
}
