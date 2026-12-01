import Foundation
import MacselectModel
import Testing

@testable import MacselectUI

@Suite("Manifest reader")
struct ManifestReaderTests {
    @Test("Restore reads what the run pipeline writes, fractional seconds included")
    func readsSharedCoding() throws {
        let manifest = Manifest(
            collectionID: CollectionID(), collectionName: "Notes", runID: RunID(),
            createdAt: Date(timeIntervalSince1970: 1_796_000_000.125), hostName: "Mac", appVersion: "1.0",
            password: PasswordStamp(ref: .default, version: 1),
            entries: [
                ManifestEntry(
                    targetPath: "a.txt", originalPath: "~/a.txt", size: 1, sha256: "",
                    modificationDate: Date(timeIntervalSince1970: 1_790_000_000.5))
            ])
        let data = try ManifestCoding.encode(manifest)

        let read = try ManifestReader.decode(data, from: URL(filePath: "/Volumes/Notes/_macselect/manifest.json"))

        #expect(read == manifest)
    }

    @Test("A broken manifest names its location")
    func brokenManifest() {
        let url = URL(filePath: "/Volumes/Notes/_macselect/manifest.json")
        #expect {
            try ManifestReader.decode(Data("{}".utf8), from: url)
        } throws: { error in
            guard case .readFailed(let path, _) = error as? MacselectError else { return false }
            return path == "/Volumes/Notes/_macselect/manifest.json"
        }
    }
}
