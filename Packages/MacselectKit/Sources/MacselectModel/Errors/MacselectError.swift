import Foundation

/// All domain errors crossing module boundaries (`throws(MacselectError)`).
/// Every case has an everyday-language message and a hint what to do (CLAUDE.md §3).
/// Associated values never contain secrets.
public enum MacselectError: Error, Hashable, Sendable, Codable {
    // MARK: Sources
    case sourceMissing(path: String)
    case accessDenied(path: String)
    case fullDiskAccessRequired(path: String)
    case systemProtected(path: String)
    case invalidRule(reason: String)

    // MARK: Target tree and names
    case invalidTreeEdit(reason: String)
    case invalidFileNameTemplate(reason: String)

    // MARK: Destinations
    case destinationUnreachable(name: String)
    case volumeNotFound(name: String)
    case networkMountFailed(url: String, detail: String)
    case insufficientSpace(volume: String, missingBytes: Int64)
    case fileTooLargeForFileSystem(fileName: String, fileSystem: String)

    // MARK: Passwords
    case passwordMissing
    case passwordIncorrect
    case keychainFailed(status: Int32)

    // MARK: Images
    case diskImageFailed(operation: String, detail: String)
    case verificationFailed(fileName: String)
    case checksumMismatch(fileName: String)

    // MARK: Storage
    case collectionFileCorrupt(fileName: String)
    case settingsFileCorrupt(fileName: String)
    case unsupportedSchemaVersion(Int)
    case writeFailed(path: String, detail: String)
    case readFailed(path: String, detail: String)

    // MARK: Process and system
    case processFailed(executable: String, exitCode: Int32, detail: String)
    case helperNotInstalled
    case helperRejected(path: String)
    case loginItemFailed(detail: String)

    // MARK: Runs
    case alreadyRunning(collectionName: String)
    case noDestinations(collectionName: String)
    case cancelled
}

// MARK: - Messages

extension MacselectError {
    private static let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)

    /// Short message in everyday language.
    public var message: LocalizedStringResource {
        switch self {
        case .sourceMissing(let path):
            LocalizedStringResource(
                "error.sourceMissing", defaultValue: "“\(path)” was not found.", bundle: Self.bundle)
        case .accessDenied(let path):
            LocalizedStringResource(
                "error.accessDenied", defaultValue: "No access to “\(path)”.", bundle: Self.bundle)
        case .fullDiskAccessRequired(let path):
            LocalizedStringResource(
                "error.fullDiskAccessRequired", defaultValue: "macselect needs Full Disk Access for “\(path)”.",
                bundle: Self.bundle)
        case .systemProtected(let path):
            LocalizedStringResource(
                "error.systemProtected",
                defaultValue: "“\(path)” is protected by the system and can’t be backed up.",
                bundle: Self.bundle)
        case .invalidRule(let reason):
            LocalizedStringResource(
                "error.invalidRule", defaultValue: "The rule is invalid: \(reason)", bundle: Self.bundle)
        case .invalidTreeEdit(let reason):
            LocalizedStringResource(
                "error.invalidTreeEdit", defaultValue: "This change to the target tree isn’t possible: \(reason)",
                bundle: Self.bundle)
        case .invalidFileNameTemplate(let reason):
            LocalizedStringResource(
                "error.invalidFileNameTemplate", defaultValue: "The file name pattern is invalid: \(reason)",
                bundle: Self.bundle)
        case .destinationUnreachable(let name):
            LocalizedStringResource(
                "error.destinationUnreachable", defaultValue: "The destination “\(name)” can’t be reached.",
                bundle: Self.bundle)
        case .volumeNotFound(let name):
            LocalizedStringResource(
                "error.volumeNotFound", defaultValue: "The drive “\(name)” isn’t connected.",
                bundle: Self.bundle)
        case .networkMountFailed(let url, _):
            LocalizedStringResource(
                "error.networkMountFailed", defaultValue: "Couldn’t connect to the share \(url).",
                bundle: Self.bundle)
        case .insufficientSpace(let volume, let missingBytes):
            LocalizedStringResource(
                "error.insufficientSpace",
                defaultValue:
                    "\(missingBytes.formatted(.byteCount(style: .file))) more space is needed on “\(volume)”.",
                bundle: Self.bundle)
        case .fileTooLargeForFileSystem(let fileName, let fileSystem):
            LocalizedStringResource(
                "error.fileTooLarge",
                defaultValue: "“\(fileName)” is too large for a drive formatted as \(fileSystem).",
                bundle: Self.bundle)
        case .passwordMissing:
            LocalizedStringResource(
                "error.passwordMissing", defaultValue: "No password is stored.", bundle: Self.bundle)
        case .passwordIncorrect:
            LocalizedStringResource(
                "error.passwordIncorrect", defaultValue: "The password is incorrect.", bundle: Self.bundle)
        case .keychainFailed:
            LocalizedStringResource(
                "error.keychainFailed", defaultValue: "The keychain refused the request.",
                bundle: Self.bundle)
        case .diskImageFailed(let operation, _):
            LocalizedStringResource(
                "error.diskImageFailed", defaultValue: "The disk image couldn’t be processed (\(operation)).",
                bundle: Self.bundle)
        case .verificationFailed(let fileName):
            LocalizedStringResource(
                "error.verificationFailed", defaultValue: "Verifying “\(fileName)” failed.",
                bundle: Self.bundle)
        case .checksumMismatch(let fileName):
            LocalizedStringResource(
                "error.checksumMismatch", defaultValue: "“\(fileName)” was damaged during transfer.",
                bundle: Self.bundle)
        case .collectionFileCorrupt(let fileName):
            LocalizedStringResource(
                "error.collectionFileCorrupt", defaultValue: "The collection file “\(fileName)” is damaged.",
                bundle: Self.bundle)
        case .settingsFileCorrupt(let fileName):
            LocalizedStringResource(
                "error.settingsFileCorrupt", defaultValue: "The settings file “\(fileName)” is damaged.",
                bundle: Self.bundle)
        case .unsupportedSchemaVersion(let version):
            LocalizedStringResource(
                "error.unsupportedSchemaVersion",
                defaultValue: "This file comes from a newer version of macselect (format \(version)).",
                bundle: Self.bundle)
        case .writeFailed(let path, _):
            LocalizedStringResource(
                "error.writeFailed", defaultValue: "Couldn’t write “\(path)”.", bundle: Self.bundle)
        case .readFailed(let path, _):
            LocalizedStringResource(
                "error.readFailed", defaultValue: "Couldn’t read “\(path)”.", bundle: Self.bundle)
        case .processFailed(let executable, let exitCode, _):
            LocalizedStringResource(
                "error.processFailed", defaultValue: "\(executable) exited with error \(exitCode).",
                bundle: Self.bundle)
        case .helperNotInstalled:
            LocalizedStringResource(
                "error.helperNotInstalled", defaultValue: "The helper for administrator files isn’t set up.",
                bundle: Self.bundle)
        case .helperRejected(let path):
            LocalizedStringResource(
                "error.helperRejected", defaultValue: "“\(path)” isn’t allowed for the helper.",
                bundle: Self.bundle)
        case .loginItemFailed:
            LocalizedStringResource(
                "error.loginItemFailed", defaultValue: "Couldn’t change the login item.",
                bundle: Self.bundle)
        case .alreadyRunning(let collectionName):
            LocalizedStringResource(
                "error.alreadyRunning", defaultValue: "“\(collectionName)” is already being backed up.",
                bundle: Self.bundle)
        case .noDestinations(let collectionName):
            LocalizedStringResource(
                "error.noDestinations", defaultValue: "“\(collectionName)” has no destination to back up to.",
                bundle: Self.bundle)
        case .cancelled:
            LocalizedStringResource("error.cancelled", defaultValue: "Cancelled.", bundle: Self.bundle)
        }
    }

    /// What the user can do about it; `nil` when there is nothing to do.
    public var recovery: LocalizedStringResource? {
        switch self {
        case .sourceMissing:
            LocalizedStringResource(
                "recovery.sourceMissing", defaultValue: "Check whether the file was moved, and reassign it.",
                bundle: Self.bundle)
        case .accessDenied, .fullDiskAccessRequired:
            LocalizedStringResource(
                "recovery.fullDiskAccess",
                defaultValue:
                    "Allow macselect in System Settings → Privacy & Security → Full Disk Access.",
                bundle: Self.bundle)
        case .invalidRule:
            LocalizedStringResource(
                "recovery.invalidRule", defaultValue: "Correct the pattern in the inspector.", bundle: Self.bundle)
        case .invalidTreeEdit:
            LocalizedStringResource(
                "recovery.invalidTreeEdit", defaultValue: "Choose a different place in the target tree.",
                bundle: Self.bundle)
        case .invalidFileNameTemplate:
            LocalizedStringResource(
                "recovery.invalidFileNameTemplate",
                defaultValue: "Correct the file name pattern in the collection’s settings.", bundle: Self.bundle)
        case .destinationUnreachable, .networkMountFailed:
            LocalizedStringResource(
                "recovery.destinationUnreachable",
                defaultValue: "Check the network and credentials, then try again.",
                bundle: Self.bundle)
        case .volumeNotFound:
            LocalizedStringResource(
                "recovery.volumeNotFound", defaultValue: "Connect the drive; the backup then starts on its own.",
                bundle: Self.bundle)
        case .insufficientSpace:
            LocalizedStringResource(
                "recovery.insufficientSpace",
                defaultValue: "Free up space or keep fewer old backups at the destination.",
                bundle: Self.bundle)
        case .fileTooLargeForFileSystem:
            LocalizedStringResource(
                "recovery.fileTooLarge", defaultValue: "Format the drive as exFAT or APFS.", bundle: Self.bundle)
        case .passwordMissing, .passwordIncorrect:
            LocalizedStringResource(
                "recovery.password", defaultValue: "Set the password again in Settings.",
                bundle: Self.bundle)
        case .checksumMismatch, .verificationFailed:
            LocalizedStringResource(
                "recovery.checksum",
                defaultValue: "Run the backup again; if it happens again, check the destination drive.",
                bundle: Self.bundle)
        case .collectionFileCorrupt:
            LocalizedStringResource(
                "recovery.collectionFileCorrupt",
                defaultValue: "macselect kept a copy of the damaged file. Import the collection again.",
                bundle: Self.bundle)
        case .settingsFileCorrupt:
            LocalizedStringResource(
                "recovery.settingsFileCorrupt",
                defaultValue: "macselect kept a copy and uses the default settings. Check them in Settings.",
                bundle: Self.bundle)
        case .unsupportedSchemaVersion:
            LocalizedStringResource(
                "recovery.unsupportedSchemaVersion", defaultValue: "Update macselect on this Mac.",
                bundle: Self.bundle)
        case .helperNotInstalled, .helperRejected:
            LocalizedStringResource(
                "recovery.helper", defaultValue: "Set up the helper in Settings.", bundle: Self.bundle)
        case .alreadyRunning:
            LocalizedStringResource(
                "recovery.alreadyRunning", defaultValue: "Wait until the running backup has finished.",
                bundle: Self.bundle)
        case .noDestinations:
            LocalizedStringResource(
                "recovery.noDestinations", defaultValue: "Add a destination under “Where” and try again.",
                bundle: Self.bundle)
        case .systemProtected, .keychainFailed, .diskImageFailed, .writeFailed, .readFailed, .processFailed,
            .loginItemFailed, .cancelled:
            nil
        }
    }

    /// Technical detail for logs; never shown as the main message and never containing secrets.
    public var technicalDetail: String? {
        switch self {
        case .networkMountFailed(_, let detail), .diskImageFailed(_, let detail), .writeFailed(_, let detail),
            .readFailed(_, let detail), .processFailed(_, _, let detail), .loginItemFailed(let detail):
            detail
        case .keychainFailed(let status):
            "OSStatus \(status)"
        default:
            nil
        }
    }
}

// MARK: - LocalizedError

extension MacselectError: LocalizedError {
    public var errorDescription: String? { String(localized: message) }
    public var recoverySuggestion: String? { recovery.map { String(localized: $0) } }
}
