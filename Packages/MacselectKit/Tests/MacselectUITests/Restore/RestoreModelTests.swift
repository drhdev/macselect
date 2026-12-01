import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Restore")
struct RestoreModelTests {
    private static let imageURL = URL(filePath: "/Backups/Enpass_2026-11-30.dmg")
    /// The fake attaches the first image at this mount point.
    private static let mountPoint = "/Volumes/fake-1"
    private static let imagePassword = "korrekt-pferd-1"

    private struct Fixture {
        let model: RestoreModel
        let fileSystem: InMemoryFileSystem
        let diskImages: FakeDiskImageService
        let secrets: InMemorySecretStore
        let vaultHash: String
    }

    private func makeFixture(defaultPasswordVersion: Int = 0) async throws -> Fixture {
        let fileSystem = InMemoryFileSystem()
        let diskImages = FakeDiskImageService(fileSystem: fileSystem)
        let secrets = InMemorySecretStore()
        _ = try await diskImages.create(
            CreateImageRequest(url: Self.imageURL, volumeName: "Enpass", sizeBytes: 1, format: .sparseImage),
            password: SecretData(Self.imagePassword))
        let vault = Data("vault".utf8)
        await fileSystem.addFile(Self.mountPoint + "/Enpass/vault.json", contents: vault)
        let vaultHash = try await fileSystem.sha256(of: URL(filePath: Self.mountPoint + "/Enpass/vault.json"))
        let manifest = Manifest(
            collectionID: SampleCollections.enpass.id, collectionName: "Enpass", runID: RunID(),
            createdAt: Date(timeIntervalSince1970: 1_796_000_000), hostName: "MacBook", appVersion: "1.0",
            password: PasswordStamp(ref: .default, version: 1),
            entries: [
                ManifestEntry(
                    targetPath: "Enpass/vault.json", originalPath: "~/Documents/Enpass/vault.json", size: 5,
                    sha256: vaultHash, modificationDate: nil),
                ManifestEntry(
                    targetPath: "Keys/config", originalPath: "~/.ssh/config", size: 0, sha256: "",
                    modificationDate: nil),
            ])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        await fileSystem.addFile(
            Self.mountPoint + "/_macselect/manifest.json", contents: try encoder.encode(manifest))
        await fileSystem.addFile(Self.mountPoint + "/Keys/config", contents: Data())

        var services = ServiceContainer.preview(collections: [])
        services.fileSystem = fileSystem
        services.fileWriter = fileSystem
        services.fileCopier = fileSystem
        services.diskImages = diskImages
        services.secrets = secrets
        let appModel = AppModel(services: services)
        appModel.settings.defaultPasswordVersion = defaultPasswordVersion
        let model = RestoreModel(appModel: appModel)
        await model.choose(Self.imageURL)
        return Fixture(
            model: model, fileSystem: fileSystem, diskImages: diskImages, secrets: secrets, vaultHash: vaultHash)
    }

    @Test func opensWithEnteredPasswordAndReadsTheManifest() async throws {
        let fixture = try await makeFixture()
        fixture.model.password = Self.imagePassword
        await fixture.model.open()
        #expect(fixture.model.error == nil)
        #expect(fixture.model.opened?.manifest.collectionName == "Enpass")
        #expect(fixture.model.rows.count == 2)
        #expect(fixture.model.password.isEmpty)
        await fixture.model.close()
        #expect(await fixture.diskImages.attachedCount == 0)
    }

    @Test func wrongPasswordLeavesNothingAttached() async throws {
        let fixture = try await makeFixture()
        fixture.model.password = "wrong"
        await fixture.model.open()
        #expect(fixture.model.error == .passwordIncorrect)
        #expect(fixture.model.opened == nil)
        #expect(await fixture.diskImages.attachedCount == 0)
    }

    @Test func emptyPasswordUsesTheStoredDefaultPassword() async throws {
        let missing = try await makeFixture()
        await missing.model.open()
        #expect(missing.model.error == .passwordMissing)

        let fixture = try await makeFixture(defaultPasswordVersion: 1)
        try await fixture.secrets.store(SecretData(Self.imagePassword), for: .imagePassword(.default, version: 1))
        await fixture.model.open()
        #expect(fixture.model.opened != nil)
    }

    @Test func missingManifestDetachesAgain() async throws {
        let fixture = try await makeFixture()
        try await fixture.fileSystem.removeItem(at: URL(filePath: Self.mountPoint + "/_macselect/manifest.json"))
        fixture.model.password = Self.imagePassword
        await fixture.model.open()
        #expect(fixture.model.error != nil)
        #expect(await fixture.diskImages.attachedCount == 0)
    }

    @Test func searchMatchesPathsIgnoringCaseAndDiacritics() async throws {
        let fixture = try await makeFixture()
        fixture.model.password = Self.imagePassword
        await fixture.model.open()
        fixture.model.searchText = "VAULT"
        #expect(fixture.model.rows.map(\.id) == ["Enpass/vault.json"])
        fixture.model.searchText = ".ssh"
        #expect(fixture.model.rows.map(\.id) == ["Keys/config"])
        fixture.model.searchText = "  "
        #expect(fixture.model.rows.count == 2)
        let entry = ManifestEntry(
            targetPath: "Café/Menü.txt", originalPath: "~/Café", size: 0, sha256: "", modificationDate: nil)
        #expect(RestoreModel.matches(entry, query: "cafe menu") == false)
        #expect(RestoreModel.matches(entry, query: "menu"))
    }

    @Test func restoreNeverOverwritesAndChecksTheChecksum() async throws {
        let fixture = try await makeFixture()
        await fixture.fileSystem.addFile("/Users/preview/Documents/Enpass/vault.json", contents: Data("old".utf8))
        fixture.model.password = Self.imagePassword
        await fixture.model.open()
        let vault = try #require(fixture.model.rows.first { $0.id == "Enpass/vault.json" }?.entry)

        let written = await fixture.model.restore([vault])

        #expect(
            written.map { $0.path(percentEncoded: false) } == ["/Users/preview/Documents/Enpass/vault (restored).json"])
        #expect(await fixture.fileSystem.contents(of: "/Users/preview/Documents/Enpass/vault.json") == Data("old".utf8))
        #expect(fixture.model.error == nil)
        #expect(fixture.model.mismatchedFiles.isEmpty)
    }

    @Test func restoreIntoFolderReportsChecksumMismatch() async throws {
        let fixture = try await makeFixture()
        fixture.model.password = Self.imagePassword
        await fixture.model.open()
        var config = try #require(fixture.model.rows.first { $0.id == "Keys/config" }?.entry)
        config.sha256 = "deadbeef"

        let written = await fixture.model.restore([config], into: URL(filePath: "/Users/preview/Desktop"))

        #expect(written.map { $0.path(percentEncoded: false) } == ["/Users/preview/Desktop/config"])
        #expect(fixture.model.mismatchedFiles == ["Keys/config"])
        #expect(fixture.model.error == .checksumMismatch(fileName: "Keys/config"))
    }

    @Test func freeURLCountsUp() async {
        let taken: Set<String> = ["/a/b.txt", "/a/b (restored).txt"]
        let url = await RestoreTarget.freeURL(for: URL(filePath: "/a/b.txt")) {
            taken.contains($0.path(percentEncoded: false))
        }
        #expect(url?.path(percentEncoded: false) == "/a/b (restored 2).txt")
        let noExtension = await RestoreTarget.freeURL(for: URL(filePath: "/a/config")) { _ in false }
        #expect(noExtension?.path(percentEncoded: false) == "/a/config")
        let full = await RestoreTarget.freeURL(for: URL(filePath: "/a/x"), maximumAttempts: 2) { _ in true }
        #expect(full == nil)
    }
}
