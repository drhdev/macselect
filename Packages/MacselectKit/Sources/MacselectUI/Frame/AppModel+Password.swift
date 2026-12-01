import Foundation
import MacselectModel
import MacselectPorts

/// Password choice per collection (concept §12.3): default password or one of its own, and "ask every run".
extension AppModel {
    /// Keychain key of a collection's own password. Version 1 until the model records versions per
    /// collection (open point, see the B6 report).
    static func ownPasswordKey(for id: CollectionID) -> SecretKey {
        .imagePassword(.collection(id), version: 1)
    }

    /// Whether the keychain holds an own password for the collection.
    func hasOwnPassword(_ id: CollectionID) async -> Bool {
        do {
            return try await services.secrets.secret(for: Self.ownPasswordKey(for: id)) != nil
        } catch {
            presentedError = error
            return false
        }
    }

    /// Stores an own password in the keychain and switches the collection to it.
    /// - Returns: `false` if the keychain refused; the error is presented.
    @discardableResult
    func setOwnPassword(
        _ secret: SecretData, for id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil
    ) async -> Bool {
        do {
            try await services.secrets.store(secret, for: Self.ownPasswordKey(for: id))
        } catch {
            presentedError = error
            return false
        }
        choosePassword(.collection(id), for: id, undoManager: undoManager, editor: editor)
        return true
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
