import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Settings")
struct SettingsModelTests {
    private struct Fixture {
        let model: SettingsModel
        let secrets = InMemorySecretStore()
        let settings = InMemorySettingsStore()

        init(
            notifier: RecordingNotifier = RecordingNotifier(),
            loginItem: FakeLoginItemManager = FakeLoginItemManager(),
            helperStatus: HelperStatus = .notInstalled
        ) {
            var services = ServiceContainer.preview(collections: [])
            services.secrets = secrets
            services.settings = settings
            services.notifier = notifier
            services.loginItem = loginItem
            services.privilegedReader = FakePrivilegedFileReader(fileSystem: InMemoryFileSystem(), status: helperStatus)
            model = SettingsModel(appModel: AppModel(services: services))
        }
    }

    @Test func savingTheDefaultPasswordCreatesANewVersion() async throws {
        let fixture = Fixture()
        let model = fixture.model
        model.newPassword = "korrekt-pferd-1"
        model.confirmation = "korrekt-pferd-1"
        await model.saveDefaultPassword()
        model.newPassword = "korrekt-pferd-2"
        model.confirmation = "korrekt-pferd-2"
        await model.saveDefaultPassword()

        #expect(model.settings.defaultPasswordVersion == 2)
        #expect(try await fixture.settings.load().defaultPasswordVersion == 2)
        let first = try #require(try await fixture.secrets.secret(for: .imagePassword(.default, version: 1)))
        let second = try #require(try await fixture.secrets.secret(for: .imagePassword(.default, version: 2)))
        #expect(first.matches(SecretData("korrekt-pferd-1")))
        #expect(second.matches(SecretData("korrekt-pferd-2")))
        #expect(model.passwordSaved)
        #expect(model.isDefaultPasswordStored)
        #expect(model.newPassword.isEmpty)
    }

    @Test func weakPasswordIsNotSaved() async {
        let fixture = Fixture()
        fixture.model.newPassword = "abc"
        fixture.model.confirmation = "abc"
        await fixture.model.saveDefaultPassword()
        #expect(await fixture.secrets.storedKeys.isEmpty)
        #expect(fixture.model.settings.defaultPasswordVersion == 0)
    }

    @Test func enablingANotificationAsksForPermission() async throws {
        let fixture = Fixture(notifier: RecordingNotifier(authorized: false))
        await fixture.model.setNotification(\.onSuccess, enabled: false)
        #expect(!fixture.model.notificationsDenied)
        #expect(try await fixture.settings.load().notifications.onSuccess == false)
        await fixture.model.setNotification(\.onSuccess, enabled: true)
        #expect(fixture.model.notificationsDenied)
        #expect(try await fixture.settings.load().notifications.onSuccess)
    }

    @Test func loginItemChangesOnlyThroughTheToggle() async {
        let loginItem = FakeLoginItemManager()
        let fixture = Fixture(loginItem: loginItem)
        await fixture.model.refresh()
        #expect(fixture.model.loginItemStatus == .notRegistered)
        await fixture.model.setOpenAtLogin(true)
        #expect(fixture.model.loginItemStatus == .enabled)
        await fixture.model.setOpenAtLogin(false)
        #expect(await loginItem.status() == .notRegistered)
    }

    @Test func helperInstallAndRemoveUpdateTheStatus() async {
        let fixture = Fixture()
        await fixture.model.refresh()
        #expect(fixture.model.helperStatus == .notInstalled)
        await fixture.model.installHelper()
        #expect(fixture.model.helperStatus == .installed(version: "1.0"))
        await fixture.model.removeHelper()
        #expect(fixture.model.helperStatus == .notInstalled)
    }

    @Test func refreshReportsFullDiskAccess() async {
        let fixture = Fixture()
        await fixture.model.refresh()
        #expect(fixture.model.hasFullDiskAccess == true)
        #expect(!fixture.model.isDefaultPasswordStored)
    }

    @Test func rootFilesOfAllCollectionsAreApprovedForTheHelper() async {
        let collection = SampleCollections.enpass
        let hosts = URL(filePath: "/private/etc/hosts")
        let resolved = ResolvedCollection(
            collectionID: collection.id, resolvedAt: .now,
            entries: [
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: hosts, targetPath: "etc/hosts", isDirectory: false, size: 10,
                    modificationDate: nil, status: .needsRoot),
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: URL(filePath: "/Users/preview/notes.txt"), targetPath: "notes.txt",
                    isDirectory: false, size: 10, modificationDate: nil, status: .ok),
            ])
        var services = ServiceContainer.preview(collections: [collection])
        services.resolver = StubCollectionResolver(result: resolved)
        let fileSystem = InMemoryFileSystem()
        let helper = FakePrivilegedFileReader(fileSystem: fileSystem)
        services.privilegedReader = helper
        let model = SettingsModel(appModel: AppModel(services: services))

        await model.findRootFiles()
        let found = model.rootFiles?.map { $0.path(percentEncoded: false) }
        #expect(found == [hosts.path(percentEncoded: false)], "only files that need root are listed")

        await model.approveRootFiles()
        #expect(model.approvedRootFileCount == 1)
        #expect(model.error == nil)
    }
}
