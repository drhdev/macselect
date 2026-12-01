import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Restore password candidates")
struct RestorePasswordCandidateTests {
    private static let imagePassword = "altes-pferd-1"

    private struct Fixture {
        let model: RestoreModel
        let diskImages: FakeDiskImageService
        let secrets: InMemorySecretStore
    }

    /// An image named `fileName`, protected with `imagePassword`, holding a valid manifest.
    private func makeFixture(
        fileName: String = "Enpass.dmg", collections: [BackupCollection] = [], defaultPasswordVersion: Int = 0,
        stored: [SecretKey: String] = [:], failing: Set<SecretKey> = []
    ) async throws -> Fixture {
        let imageURL = URL(filePath: "/Backups/\(fileName)")
        let fileSystem = InMemoryFileSystem()
        let diskImages = FakeDiskImageService(fileSystem: fileSystem)
        _ = try await diskImages.create(
            CreateImageRequest(url: imageURL, volumeName: "Enpass", sizeBytes: 1, format: .sparseImage),
            password: SecretData(Self.imagePassword))
        let manifest = Manifest(
            collectionID: CollectionID(), collectionName: "Enpass", runID: RunID(), createdAt: Date(),
            hostName: "MacBook", appVersion: "1.0", password: PasswordStamp(ref: .default, version: 1), entries: [])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        await fileSystem.addFile("/Volumes/fake-1/_macselect/manifest.json", contents: try encoder.encode(manifest))
        let secrets = InMemorySecretStore(secrets: stored.mapValues { SecretData($0) })

        var services = ServiceContainer.preview(collections: collections)
        services.fileSystem = fileSystem
        services.fileWriter = fileSystem
        services.diskImages = diskImages
        services.secrets = failing.isEmpty ? secrets : FailingSecretStore(base: secrets, failing: failing)
        let appModel = AppModel(services: services)
        appModel.replaceCollections(collections)
        appModel.settings.defaultPasswordVersion = defaultPasswordVersion
        let model = RestoreModel(appModel: appModel)
        await model.choose(imageURL)
        return Fixture(model: model, diskImages: diskImages, secrets: secrets)
    }

    private func attachCount(_ fixture: Fixture) async -> Int {
        await fixture.diskImages.log.filter { $0 == .attach }.count
    }

    private func collection(named name: String, password: PasswordRef) -> BackupCollection {
        var collection = BackupCollection(name: name)
        collection.action.fileNameTemplate = "{collection}.dmg"
        collection.action.password = password
        return collection
    }

    // MARK: Order

    @Test func olderDefaultPasswordVersionsAreTriedNewestFirst() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 3,
            stored: [
                .imagePassword(.default, version: 3): "neu-3",
                .imagePassword(.default, version: 2): Self.imagePassword,
                .imagePassword(.default, version: 1): "uralt-1",
            ])
        await fixture.model.open()
        #expect(fixture.model.error == nil)
        #expect(fixture.model.opened != nil)
        #expect(await attachCount(fixture) == 2)
        await fixture.model.close()
    }

    @Test func aWrongEnteredPasswordFallsBackToTheStoredOnes() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 1, stored: [.imagePassword(.default, version: 1): Self.imagePassword])
        fixture.model.password = "vertippt"
        await fixture.model.open()
        #expect(fixture.model.opened != nil)
        #expect(fixture.model.password.isEmpty)
        #expect(await attachCount(fixture) == 2)
        await fixture.model.close()
    }

    @Test func theCollectionsOwnPasswordVersionsFollowWhenTheNameMatches() async throws {
        let enpass = collection(named: "Enpass", password: .collection(CollectionID(), version: 1))
        var own = enpass
        own.action.password = .collection(enpass.id, version: 2)
        let fixture = try await makeFixture(
            collections: [own], defaultPasswordVersion: 1,
            stored: [
                .imagePassword(.default, version: 1): "standard-1",
                .collectionPassword(own.id, version: 2): "eigen-2",
                .collectionPassword(own.id, version: 1): Self.imagePassword,
            ])
        let keys = await fixture.model.storedPasswordKeys(for: URL(filePath: "/Backups/Enpass.dmg"))
        #expect(
            keys == [
                .imagePassword(.default, version: 1), .collectionPassword(own.id, version: 2),
                .collectionPassword(own.id, version: 1),
            ])
        await fixture.model.open()
        #expect(fixture.model.opened != nil)
        #expect(await attachCount(fixture) == 3)
        await fixture.model.close()
    }

    @Test func aCollectionBackOnTheDefaultPasswordStillOffersItsOldOwnPasswords() async throws {
        let enpass = collection(named: "Enpass", password: .default)
        let fixture = try await makeFixture(
            collections: [enpass], stored: [.collectionPassword(enpass.id, version: 1): Self.imagePassword])
        await fixture.model.open()
        #expect(fixture.model.opened != nil)
        await fixture.model.close()
    }

    @Test func collectionsWithOtherNamesAreNotTried() async throws {
        let other = collection(named: "Photos", password: .collection(CollectionID(), version: 1))
        var own = other
        own.action.password = .collection(other.id, version: 1)
        let fixture = try await makeFixture(
            collections: [own], stored: [.collectionPassword(own.id, version: 1): Self.imagePassword])
        await fixture.model.open()
        #expect(fixture.model.error == .passwordMissing)
        #expect(await attachCount(fixture) == 0)
    }

    // MARK: Errors

    @Test func allWrongPasswordsEndWithPasswordIncorrect() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 2,
            stored: [.imagePassword(.default, version: 2): "a", .imagePassword(.default, version: 1): "b"])
        await fixture.model.open()
        #expect(fixture.model.error == .passwordIncorrect)
        #expect(fixture.model.opened == nil)
        #expect(await fixture.diskImages.attachedCount == 0)
    }

    @Test func anErrorOtherThanAWrongPasswordStops() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 2,
            stored: [
                .imagePassword(.default, version: 2): "a", .imagePassword(.default, version: 1): Self.imagePassword,
            ])
        await fixture.diskImages.fail(.attach, with: .diskImageFailed(operation: "attach", detail: "busy"))
        await fixture.model.open()
        #expect(fixture.model.error == .diskImageFailed(operation: "attach", detail: "busy"))
        #expect(await attachCount(fixture) == 1)
    }

    @Test func aKeychainErrorSkipsOnlyThatCandidate() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 2, stored: [.imagePassword(.default, version: 1): Self.imagePassword],
            failing: [.imagePassword(.default, version: 2)])
        await fixture.model.open()
        #expect(fixture.model.error == nil)
        #expect(fixture.model.opened != nil)
        await fixture.model.close()
    }

    @Test func aWrongPasswordExplainsTheFailureBeforeAKeychainError() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 2, stored: [.imagePassword(.default, version: 1): "falsch"],
            failing: [.imagePassword(.default, version: 2)])
        await fixture.model.open()
        #expect(fixture.model.error == .passwordIncorrect)
    }

    @Test func theKeychainErrorIsReportedWhenNothingElseWasTried() async throws {
        let fixture = try await makeFixture(
            defaultPasswordVersion: 2, failing: [.imagePassword(.default, version: 2)])
        await fixture.model.open()
        #expect(fixture.model.error == FailingSecretStore.error)
        #expect(await attachCount(fixture) == 0)
    }

    // MARK: Pure helpers

    @Test func defaultKeysCountDownFromTheCurrentVersion() {
        #expect(RestorePasswordCandidates.defaultPasswordKeys(defaultVersion: 0).isEmpty)
        #expect(
            RestorePasswordCandidates.defaultPasswordKeys(defaultVersion: 2) == [
                .imagePassword(.default, version: 2), .imagePassword(.default, version: 1),
            ])
        let id = CollectionID()
        #expect(RestorePasswordCandidates.collectionPasswordKeys(id, latestVersion: nil).isEmpty)
        #expect(
            RestorePasswordCandidates.collectionPasswordKeys(id, latestVersion: 1) == [
                .collectionPassword(id, version: 1)
            ])
    }

    @Test func theHostPlaceholderMatchesInAnyLetterCase() {
        var enpass = collection(named: "Enpass", password: .default)
        enpass.action.fileNameTemplate = "{collection}-{HOST}.dmg"
        let matching = RestorePasswordCandidates.collections(
            forImageNamed: "Enpass-MacBook.dmg", in: [enpass], fileNames: HostlessFileNames())
        #expect(matching.map(\.id) == [enpass.id])
    }

    @Test func continuousArchivesAreRecognizedByTheirBundleName() {
        let enpass = collection(named: "Enpass", password: .default)
        let photos = collection(named: "Photos", password: .default)
        let matching = RestorePasswordCandidates.collections(
            forImageNamed: "enpass.sparsebundle", in: [photos, enpass], fileNames: StubFileNameRenderer())
        #expect(matching.map(\.id) == [enpass.id])
    }
}

/// A keychain that fails for some keys and otherwise reads `base`.
private actor FailingSecretStore: SecretStoring {
    static let error = MacselectError.keychainFailed(status: -25308)
    private let base: InMemorySecretStore
    private let failing: Set<SecretKey>

    init(base: InMemorySecretStore, failing: Set<SecretKey>) {
        self.base = base
        self.failing = failing
    }

    func secret(for key: SecretKey) async throws(MacselectError) -> SecretData? {
        if failing.contains(key) { throw Self.error }
        return try await base.secret(for: key)
    }

    func store(_ secret: SecretData, for key: SecretKey) async throws(MacselectError) {
        try await base.store(secret, for: key)
    }

    func deleteSecret(for key: SecretKey) async throws(MacselectError) {
        try await base.deleteSecret(for: key)
    }
}

/// Recognizes a name only when the template no longer contains a `{host}` placeholder in any letter case.
private struct HostlessFileNames: FileNameRendering {
    func render(_ template: String, context: FileNameContext) -> String { template }
    func validate(_ template: String) -> MacselectError? { nil }
    func matches(_ fileName: String, template: String, collectionName: String, hostName: String) -> Bool {
        !template.localizedCaseInsensitiveContains("{host}")
    }
}
