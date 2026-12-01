import Foundation
import MacselectModel

/// The catalog entry behind one text of a `MacselectError`: its key in the model's string catalog, the English
/// format string and the arguments, in the order the catalog's format specifiers expect them.
///
/// The tool cannot use `MacselectError.message` itself: it resolves its bundle through the generated
/// `Bundle.module`, which stops the process when the resource bundle is not next to the executable (E16).
/// So the keys and English texts are mirrored here; `CommandLineErrorTextTests` compares them with the
/// model's catalog for every case, so a change there fails the tests instead of drifting.
nonisolated struct ErrorTextSpec: Equatable, Sendable {
    /// One format argument.
    enum Argument: Equatable, Sendable {
        /// `%@`
        case text(String)
        /// `%lld`
        case integer(Int)
        /// `%d`
        case int32(Int32)
        /// A size in bytes, formatted for the user's locale and passed as `%@`.
        case byteCount(Int64)
    }

    var key: String
    /// The English text with `printf` specifiers, used when the catalog is missing.
    var englishFormat: String
    var arguments: [Argument] = []

    // MARK: Messages

    /// The everyday-language message of `error`; mirrors `MacselectError.message`.
    static func message(for error: MacselectError) -> ErrorTextSpec {
        switch error {
        case .sourceMissing(let path):
            ErrorTextSpec(key: "error.sourceMissing", englishFormat: "“%@” was not found.", arguments: [.text(path)])
        case .accessDenied(let path):
            ErrorTextSpec(key: "error.accessDenied", englishFormat: "No access to “%@”.", arguments: [.text(path)])
        case .fullDiskAccessRequired(let path):
            ErrorTextSpec(
                key: "error.fullDiskAccessRequired", englishFormat: "macselect needs Full Disk Access for “%@”.",
                arguments: [.text(path)])
        case .systemProtected(let path):
            ErrorTextSpec(
                key: "error.systemProtected", englishFormat: "“%@” is protected by the system and can’t be backed up.",
                arguments: [.text(path)])
        case .invalidRule(let reason):
            ErrorTextSpec(
                key: "error.invalidRule", englishFormat: "The rule is invalid: %@", arguments: [.text(reason)])
        case .invalidTreeEdit(let reason):
            ErrorTextSpec(
                key: "error.invalidTreeEdit", englishFormat: "This change to the target tree isn’t possible: %@",
                arguments: [.text(reason)])
        case .invalidFileNameTemplate(let reason):
            ErrorTextSpec(
                key: "error.invalidFileNameTemplate", englishFormat: "The file name pattern is invalid: %@",
                arguments: [.text(reason)])
        case .destinationUnreachable(let name):
            ErrorTextSpec(
                key: "error.destinationUnreachable", englishFormat: "The destination “%@” can’t be reached.",
                arguments: [.text(name)])
        case .volumeNotFound(let name):
            ErrorTextSpec(
                key: "error.volumeNotFound", englishFormat: "The drive “%@” isn’t connected.", arguments: [.text(name)])
        case .networkMountFailed(let url, _):
            ErrorTextSpec(
                key: "error.networkMountFailed", englishFormat: "Couldn’t connect to the share %@.",
                arguments: [.text(url)])
        case .insufficientSpace(let volume, let missingBytes):
            ErrorTextSpec(
                key: "error.insufficientSpace", englishFormat: "%1$@ more space is needed on “%2$@”.",
                arguments: [.byteCount(missingBytes), .text(volume)])
        case .fileTooLargeForFileSystem(let fileName, let fileSystem):
            ErrorTextSpec(
                key: "error.fileTooLarge", englishFormat: "“%1$@” is too large for a drive formatted as %2$@.",
                arguments: [.text(fileName), .text(fileSystem)])
        case .passwordMissing:
            ErrorTextSpec(key: "error.passwordMissing", englishFormat: "No password is stored.")
        case .passwordIncorrect:
            ErrorTextSpec(key: "error.passwordIncorrect", englishFormat: "The password is incorrect.")
        case .keychainFailed:
            ErrorTextSpec(key: "error.keychainFailed", englishFormat: "The keychain refused the request.")
        case .diskImageFailed(let operation, _):
            ErrorTextSpec(
                key: "error.diskImageFailed", englishFormat: "The disk image couldn’t be processed (%@).",
                arguments: [.text(operation)])
        case .verificationFailed(let fileName):
            ErrorTextSpec(
                key: "error.verificationFailed", englishFormat: "Verifying “%@” failed.", arguments: [.text(fileName)])
        case .checksumMismatch(let fileName):
            ErrorTextSpec(
                key: "error.checksumMismatch", englishFormat: "“%@” was damaged during transfer.",
                arguments: [.text(fileName)])
        case .collectionFileCorrupt(let fileName):
            ErrorTextSpec(
                key: "error.collectionFileCorrupt", englishFormat: "The collection file “%@” is damaged.",
                arguments: [.text(fileName)])
        case .settingsFileCorrupt(let fileName):
            ErrorTextSpec(
                key: "error.settingsFileCorrupt", englishFormat: "The settings file “%@” is damaged.",
                arguments: [.text(fileName)])
        case .unsupportedSchemaVersion(let version):
            ErrorTextSpec(
                key: "error.unsupportedSchemaVersion",
                englishFormat: "This file comes from a newer version of macselect (format %lld).",
                arguments: [.integer(version)])
        case .writeFailed(let path, _):
            ErrorTextSpec(key: "error.writeFailed", englishFormat: "Couldn’t write “%@”.", arguments: [.text(path)])
        case .readFailed(let path, _):
            ErrorTextSpec(key: "error.readFailed", englishFormat: "Couldn’t read “%@”.", arguments: [.text(path)])
        case .processFailed(let executable, let exitCode, _):
            ErrorTextSpec(
                key: "error.processFailed", englishFormat: "%1$@ exited with error %2$d.",
                arguments: [.text(executable), .int32(exitCode)])
        case .helperNotInstalled:
            ErrorTextSpec(
                key: "error.helperNotInstalled", englishFormat: "The helper for administrator files isn’t set up.")
        case .helperRejected(let path):
            ErrorTextSpec(
                key: "error.helperRejected", englishFormat: "“%@” isn’t allowed for the helper.",
                arguments: [.text(path)])
        case .loginItemFailed:
            ErrorTextSpec(key: "error.loginItemFailed", englishFormat: "Couldn’t change the login item.")
        case .alreadyRunning(let collectionName):
            ErrorTextSpec(
                key: "error.alreadyRunning", englishFormat: "“%@” is already being backed up.",
                arguments: [.text(collectionName)])
        case .noDestinations(let collectionName):
            ErrorTextSpec(
                key: "error.noDestinations", englishFormat: "“%@” has no destination to back up to.",
                arguments: [.text(collectionName)])
        case .cancelled:
            ErrorTextSpec(key: "error.cancelled", englishFormat: "Cancelled.")
        }
    }

    // MARK: Hints

    /// What the user can do about `error`, or `nil`; mirrors `MacselectError.recovery`.
    static func hint(for error: MacselectError) -> ErrorTextSpec? {
        switch error {
        case .sourceMissing:
            ErrorTextSpec(
                key: "recovery.sourceMissing", englishFormat: "Check whether the file was moved, and reassign it.")
        case .accessDenied, .fullDiskAccessRequired:
            ErrorTextSpec(
                key: "recovery.fullDiskAccess",
                englishFormat: "Allow macselect in System Settings → Privacy & Security → Full Disk Access.")
        case .invalidRule:
            ErrorTextSpec(key: "recovery.invalidRule", englishFormat: "Correct the pattern in the inspector.")
        case .invalidTreeEdit:
            ErrorTextSpec(
                key: "recovery.invalidTreeEdit", englishFormat: "Choose a different place in the target tree.")
        case .invalidFileNameTemplate:
            ErrorTextSpec(
                key: "recovery.invalidFileNameTemplate",
                englishFormat: "Correct the file name pattern in the collection’s settings.")
        case .destinationUnreachable, .networkMountFailed:
            ErrorTextSpec(
                key: "recovery.destinationUnreachable",
                englishFormat: "Check the network and credentials, then try again.")
        case .volumeNotFound:
            ErrorTextSpec(
                key: "recovery.volumeNotFound", englishFormat: "Connect the drive; the backup then starts on its own.")
        case .insufficientSpace:
            ErrorTextSpec(
                key: "recovery.insufficientSpace",
                englishFormat: "Free up space or keep fewer old backups at the destination.")
        case .fileTooLargeForFileSystem:
            ErrorTextSpec(key: "recovery.fileTooLarge", englishFormat: "Format the drive as exFAT or APFS.")
        case .passwordMissing, .passwordIncorrect:
            ErrorTextSpec(key: "recovery.password", englishFormat: "Set the password again in Settings.")
        case .checksumMismatch, .verificationFailed:
            ErrorTextSpec(
                key: "recovery.checksum",
                englishFormat: "Run the backup again; if it happens again, check the destination drive.")
        case .collectionFileCorrupt:
            ErrorTextSpec(
                key: "recovery.collectionFileCorrupt",
                englishFormat: "macselect kept a copy of the damaged file. Import the collection again.")
        case .settingsFileCorrupt:
            ErrorTextSpec(
                key: "recovery.settingsFileCorrupt",
                englishFormat: "macselect kept a copy and uses the default settings. Check them in Settings.")
        case .unsupportedSchemaVersion:
            ErrorTextSpec(key: "recovery.unsupportedSchemaVersion", englishFormat: "Update macselect on this Mac.")
        case .helperNotInstalled, .helperRejected:
            ErrorTextSpec(key: "recovery.helper", englishFormat: "Set up the helper in Settings.")
        case .alreadyRunning:
            ErrorTextSpec(key: "recovery.alreadyRunning", englishFormat: "Wait until the running backup has finished.")
        case .noDestinations:
            ErrorTextSpec(
                key: "recovery.noDestinations", englishFormat: "Add a destination under “Where” and try again.")
        case .systemProtected, .keychainFailed, .diskImageFailed, .writeFailed, .readFailed, .processFailed,
            .loginItemFailed, .cancelled:
            nil
        }
    }
}
