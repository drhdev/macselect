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
    /// (newest first). A wrong password moves on to the next candidate; any other attach error stops. A
    /// keychain error skips only that candidate. Each stored secret is read from the keychain right before its
    /// attempt and not kept afterwards.
    /// - Returns: the mounted image.
    /// - Throws: `passwordIncorrect` when at least one candidate was tried and none fitted; otherwise the first
    ///   keychain error, if any; otherwise `passwordMissing` (nothing to try); or the error of attaching.
    func attachWithPasswordCandidates(_ imageURL: URL) async throws(MacselectError) -> MountedImage {
        let services = appModel.services
        var triedAny = false
        if !password.isEmpty {
            triedAny = true
            if let mounted = try await attach(imageURL, with: SecretData(password)) { return mounted }
        }
        var firstKeychainError: MacselectError?
        for key in await storedPasswordKeys(for: imageURL) {
            let stored: SecretData?
            do throws(MacselectError) {
                stored = try await services.secrets.secret(for: key)
            } catch {
                // Another candidate may still open the image; reported only if nothing else explains the failure.
                if firstKeychainError == nil { firstKeychainError = error }
                continue
            }
            guard let secret = stored else { continue }
            triedAny = true
            if let mounted = try await attach(imageURL, with: secret) { return mounted }
        }
        if triedAny { throw .passwordIncorrect }
        throw firstKeychainError ?? .passwordMissing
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
