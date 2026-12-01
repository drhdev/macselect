import Foundation
import MacselectModel
import MacselectPorts

/// Finding the password that opens an image (concept §12.3): old images keep the password they were made
/// with, so every stored version is a candidate.
extension RestoreModel {
    /// Attaches `imageURL` with the first password that opens it.
    ///
    /// Order: the entered password, then every stored version of the default password (newest first), then
    /// every version of the own password of each collection whose naming scheme matches the file name
    /// (newest first). A wrong password moves on to the next candidate; any other error stops. Each stored
    /// secret is read from the keychain right before its attempt and not kept afterwards.
    /// - Returns: the mounted image.
    /// - Throws: `passwordMissing` when there was nothing to try, `passwordIncorrect` when no candidate
    ///   fitted, otherwise the error of the keychain or of attaching.
    func attachWithPasswordCandidates(_ imageURL: URL) async throws(MacselectError) -> MountedImage {
        let services = appModel.services
        var triedAny = false
        if !password.isEmpty {
            triedAny = true
            if let mounted = try await attach(imageURL, with: SecretData(password)) { return mounted }
        }
        for key in await storedPasswordKeys(for: imageURL) {
            guard let secret = try await services.secrets.secret(for: key) else { continue }
            triedAny = true
            if let mounted = try await attach(imageURL, with: secret) { return mounted }
        }
        throw triedAny ? .passwordIncorrect : .passwordMissing
    }

    /// The keychain keys to try for an image, in order; holds no secrets.
    func storedPasswordKeys(for imageURL: URL) async -> [SecretKey] {
        var keys = RestorePasswordCandidates.defaultPasswordKeys(
            defaultVersion: appModel.settings.defaultPasswordVersion)
        let matching = RestorePasswordCandidates.collections(
            forImageNamed: imageURL.lastPathComponent, in: appModel.collections,
            fileNames: appModel.services.fileNames)
        for collection in matching {
            let latest = await appModel.latestOwnPasswordVersion(collection.id)
            keys += RestorePasswordCandidates.collectionPasswordKeys(collection.id, latestVersion: latest)
        }
        return keys
    }

    /// One attempt; `nil` when the password is wrong.
    private func attach(_ imageURL: URL, with secret: SecretData) async throws(MacselectError) -> MountedImage? {
        do throws(MacselectError) {
            return try await appModel.services.diskImages.attach(imageURL, password: secret)
        } catch .passwordIncorrect {
            return nil
        }
    }
}
