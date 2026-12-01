import Foundation
import MacselectModel
import MacselectPorts

/// Which stored passwords the restore window tries for an image, in order (concept §12.3, gap 5).
///
/// Only keychain keys are computed here, never secrets: each secret is read right before its attempt and
/// dropped right after it.
///
/// The manifest that names the collection lies inside the encrypted image, so before mounting the
/// collection can only be recognized by the image's file name, through the collection's naming scheme.
nonisolated enum RestorePasswordCandidates {
    /// The bundle name of the continuous archive, the same for every run (see the run pipeline).
    static let sparseBundleTemplate = "{collection}.sparsebundle"

    /// Every stored version of the default password, newest first.
    /// - Parameter defaultVersion: `AppSettings.defaultPasswordVersion`; 0 when none was ever stored.
    /// - Returns: the keys from `defaultVersion` down to 1.
    static func defaultPasswordKeys(defaultVersion: Int) -> [SecretKey] {
        guard defaultVersion > 0 else { return [] }
        return (1...defaultVersion).reversed().map { .imagePassword(.default, version: $0) }
    }

    /// Every version of a collection's own password, newest first.
    /// - Parameters:
    ///   - id: the collection.
    ///   - latestVersion: its newest stored version, `nil` when it never had its own password.
    /// - Returns: the keys from `latestVersion` down to 1.
    static func collectionPasswordKeys(_ id: CollectionID, latestVersion: Int?) -> [SecretKey] {
        guard let latestVersion, latestVersion > 0 else { return [] }
        return (1...latestVersion).reversed().map { .collectionPassword(id, version: $0) }
    }

    /// The collections whose images could carry this file name.
    ///
    /// `{host}` in a template (in any letter case, like every placeholder) is matched as any text, because the
    /// image may come from another Mac and the window does not know this Mac's name.
    /// - Parameters:
    ///   - fileName: the last path component of the chosen image.
    ///   - collections: the collections of this Mac.
    ///   - fileNames: the naming facade that recognizes rendered names.
    /// - Returns: the matching collections in their original order.
    static func collections(
        forImageNamed fileName: String, in collections: [BackupCollection], fileNames: any FileNameRendering
    ) -> [BackupCollection] {
        collections.filter { collection in
            let template = collection.action.fileNameTemplate.replacing(#/\{host\}/#.ignoresCase(), with: "{date}")
            return fileNames.matches(fileName, template: template, collectionName: collection.name, hostName: "")
                || fileNames.matches(
                    fileName, template: sparseBundleTemplate, collectionName: collection.name, hostName: "")
        }
    }
}
