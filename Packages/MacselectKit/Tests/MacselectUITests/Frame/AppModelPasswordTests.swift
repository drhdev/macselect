import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("AppModel own password versions")
struct AppModelPasswordTests {
    private func makeModel() -> (AppModel, InMemorySecretStore, BackupCollection) {
        let collection = SampleCollections.enpass
        let secrets = InMemorySecretStore()
        var services = ServiceContainer.preview(collections: [collection])
        services.secrets = secrets
        let model = AppModel(services: services)
        model.replaceCollections([collection])
        return (model, secrets, collection)
    }

    @Test("A first own password is stored as version 1 under collection.<UUID>.v1")
    func firstOwnPassword() async throws {
        let (model, secrets, collection) = makeModel()
        #expect(await !model.hasOwnPassword(collection.id))

        #expect(await model.setOwnPassword(SecretData("first"), for: collection.id, undoManager: nil))

        #expect(model.collections[0].action.password == .collection(collection.id, version: 1))
        #expect(
            try await secrets.secret(for: .collectionPassword(collection.id, version: 1))?.matches(SecretData("first"))
                == true)
        #expect(await model.hasOwnPassword(collection.id))
    }

    @Test("A new own password gets the next version and keeps the old one for older images")
    func newOwnPasswordBumpsVersion() async throws {
        let (model, secrets, collection) = makeModel()
        await model.setOwnPassword(SecretData("first"), for: collection.id, undoManager: nil)
        await model.setOwnPassword(SecretData("second"), for: collection.id, undoManager: nil)

        #expect(model.collections[0].action.password == .collection(collection.id, version: 2))
        #expect(
            try await secrets.secret(for: .collectionPassword(collection.id, version: 1))?.matches(SecretData("first"))
                == true)
        #expect(
            try await secrets.secret(for: .collectionPassword(collection.id, version: 2))?.matches(SecretData("second"))
                == true)
    }

    @Test("Switching back to the own password finds the newest version in the keychain")
    func chooseOwnPasswordAfterDefault() async throws {
        let (model, secrets, collection) = makeModel()
        try await secrets.store(SecretData("a"), for: .collectionPassword(collection.id, version: 1))
        try await secrets.store(SecretData("b"), for: .collectionPassword(collection.id, version: 2))
        model.choosePassword(.default, for: collection.id, undoManager: nil)

        #expect(await model.latestOwnPasswordVersion(collection.id) == 2)
        await model.chooseOwnPassword(for: collection.id, undoManager: nil)
        #expect(model.collections[0].action.password == .collection(collection.id, version: 2))

        // A new password after switching back and forth never overwrites an existing version.
        model.choosePassword(.default, for: collection.id, undoManager: nil)
        await model.setOwnPassword(SecretData("c"), for: collection.id, undoManager: nil)
        #expect(model.collections[0].action.password == .collection(collection.id, version: 3))
        #expect(
            try await secrets.secret(for: .collectionPassword(collection.id, version: 2))?.matches(SecretData("b"))
                == true)
    }

    @Test("Settings list the collections with their own password and its version")
    func settingsShowOwnPasswordVersions() async {
        let (model, _, collection) = makeModel()
        await model.setOwnPassword(SecretData("first"), for: collection.id, undoManager: nil)
        let settings = SettingsModel(appModel: model)

        #expect(
            settings.ownPasswordCollections == [
                SettingsModel.OwnPasswordCollection(id: collection.id, name: collection.name, version: 1)
            ])
    }
}
