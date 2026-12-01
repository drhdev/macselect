import Foundation
import MacselectModel
import MacselectPorts

/// Password choice per collection (concept §12.3): default password or one of its own, and "ask every run".
extension AppModel {
    /// Upper bound when looking for stored versions of an own password in the keychain.
    static let maximumOwnPasswordVersion = 100

    /// The newest stored version of the collection's own password, `nil` if it has none.
    ///
    /// A collection that uses its own password records the version in its `PasswordRef`. After switching
    /// back to the default password the version is no longer in the collection, so the keychain is asked
    /// for `collection.<UUID>.v1`, `.v2`, … until one is missing (E18).
    func latestOwnPasswordVersion(_ id: CollectionID) async -> Int? {
        if let collection = collections.first(where: { $0.id == id }),
            let version = collection.action.password.collectionVersion
        {
            return version
        }
        var latest: Int?
        do {
            for version in 1...Self.maximumOwnPasswordVersion {
                guard try await services.secrets.secret(for: .collectionPassword(id, version: version)) != nil
                else { break }
                latest = version
            }
        } catch {
            presentedError = error
        }
        return latest
    }

    /// Whether the keychain holds an own password for the collection.
    func hasOwnPassword(_ id: CollectionID) async -> Bool {
        await latestOwnPasswordVersion(id) != nil
    }

    /// Stores a new own password under the next version and switches the collection to it. Older images
    /// keep the version they were made with, so their password stays in the keychain.
    /// - Returns: `false` if the keychain refused; the error is presented.
    @discardableResult
    func setOwnPassword(
        _ secret: SecretData, for id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil
    ) async -> Bool {
        let version = (await latestOwnPasswordVersion(id) ?? 0) + 1
        do {
            try await services.secrets.store(secret, for: .collectionPassword(id, version: version))
        } catch {
            presentedError = error
            return false
        }
        choosePassword(.collection(id, version: version), for: id, undoManager: undoManager, editor: editor)
        return true
    }

    /// Switches the collection back to its newest stored own password.
    func chooseOwnPassword(for id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil) async {
        guard let version = await latestOwnPasswordVersion(id) else { return }
        choosePassword(.collection(id, version: version), for: id, undoManager: undoManager, editor: editor)
    }

    /// Switches between the default password and the collection's own one.
    func choosePassword(
        _ ref: PasswordRef, for id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil
    ) {
        updateCollection(
            id, \.action.password, to: ref,
            actionName: LocalizedStringResource("Change Password Choice", bundle: .macselectUI),
            undoManager: undoManager, editor: editor)
    }

    /// Stores the password of a network share in the keychain under its URL and user name.
    func storeNetworkCredential(_ secret: SecretData, for destination: Destination) async {
        guard case .networkShare(let url, let username?) = destination.kind else { return }
        do {
            try await services.secrets.store(secret, for: .networkCredential(url: url, username: username))
        } catch {
            presentedError = error
        }
    }
}
