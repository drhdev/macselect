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
                "error.sourceMissing", defaultValue: "„\(path)“ wurde nicht gefunden.", bundle: Self.bundle)
        case .accessDenied(let path):
            LocalizedStringResource(
                "error.accessDenied", defaultValue: "Kein Zugriff auf „\(path)“.", bundle: Self.bundle)
        case .fullDiskAccessRequired(let path):
            LocalizedStringResource(
                "error.fullDiskAccessRequired", defaultValue: "Für „\(path)“ braucht macselect Festplattenvollzugriff.",
                bundle: Self.bundle)
        case .systemProtected(let path):
            LocalizedStringResource(
                "error.systemProtected",
                defaultValue: "„\(path)“ ist vom System geschützt und kann nicht gesichert werden.",
                bundle: Self.bundle)
        case .invalidRule(let reason):
            LocalizedStringResource(
                "error.invalidRule", defaultValue: "Die Regel ist ungültig: \(reason)", bundle: Self.bundle)
        case .destinationUnreachable(let name):
            LocalizedStringResource(
                "error.destinationUnreachable", defaultValue: "Das Ziel „\(name)“ ist nicht erreichbar.",
                bundle: Self.bundle)
        case .volumeNotFound(let name):
            LocalizedStringResource(
                "error.volumeNotFound", defaultValue: "Das Laufwerk „\(name)“ ist nicht angeschlossen.",
                bundle: Self.bundle)
        case .networkMountFailed(let url, _):
            LocalizedStringResource(
                "error.networkMountFailed", defaultValue: "Die Freigabe \(url) konnte nicht verbunden werden.",
                bundle: Self.bundle)
        case .insufficientSpace(let volume, let missingBytes):
            LocalizedStringResource(
                "error.insufficientSpace",
                defaultValue: "Es fehlen \(missingBytes.formatted(.byteCount(style: .file))) auf „\(volume)“.",
                bundle: Self.bundle)
        case .fileTooLargeForFileSystem(let fileName, let fileSystem):
            LocalizedStringResource(
                "error.fileTooLarge", defaultValue: "„\(fileName)“ ist zu groß für ein Laufwerk mit \(fileSystem).",
                bundle: Self.bundle)
        case .passwordMissing:
            LocalizedStringResource(
                "error.passwordMissing", defaultValue: "Es ist kein Passwort hinterlegt.", bundle: Self.bundle)
        case .passwordIncorrect:
            LocalizedStringResource(
                "error.passwordIncorrect", defaultValue: "Das Passwort ist falsch.", bundle: Self.bundle)
        case .keychainFailed:
            LocalizedStringResource(
                "error.keychainFailed", defaultValue: "Der Schlüsselbund hat die Anfrage abgelehnt.",
                bundle: Self.bundle)
        case .diskImageFailed(let operation, _):
            LocalizedStringResource(
                "error.diskImageFailed", defaultValue: "Das Disk-Image konnte nicht verarbeitet werden (\(operation)).",
                bundle: Self.bundle)
        case .verificationFailed(let fileName):
            LocalizedStringResource(
                "error.verificationFailed", defaultValue: "Die Prüfung von „\(fileName)“ ist fehlgeschlagen.",
                bundle: Self.bundle)
        case .checksumMismatch(let fileName):
            LocalizedStringResource(
                "error.checksumMismatch", defaultValue: "„\(fileName)“ ist beim Übertragen beschädigt worden.",
                bundle: Self.bundle)
        case .collectionFileCorrupt(let fileName):
            LocalizedStringResource(
                "error.collectionFileCorrupt", defaultValue: "Die Sammlungsdatei „\(fileName)“ ist beschädigt.",
                bundle: Self.bundle)
        case .unsupportedSchemaVersion(let version):
            LocalizedStringResource(
                "error.unsupportedSchemaVersion",
                defaultValue: "Diese Datei stammt aus einer neueren macselect-Version (Format \(version)).",
                bundle: Self.bundle)
        case .writeFailed(let path, _):
            LocalizedStringResource(
                "error.writeFailed", defaultValue: "„\(path)“ konnte nicht geschrieben werden.", bundle: Self.bundle)
        case .readFailed(let path, _):
            LocalizedStringResource(
                "error.readFailed", defaultValue: "„\(path)“ konnte nicht gelesen werden.", bundle: Self.bundle)
        case .processFailed(let executable, let exitCode, _):
            LocalizedStringResource(
                "error.processFailed", defaultValue: "\(executable) ist mit Fehler \(exitCode) beendet worden.",
                bundle: Self.bundle)
        case .helperNotInstalled:
            LocalizedStringResource(
                "error.helperNotInstalled", defaultValue: "Der Helfer für Administratordateien ist nicht eingerichtet.",
                bundle: Self.bundle)
        case .helperRejected(let path):
            LocalizedStringResource(
                "error.helperRejected", defaultValue: "„\(path)“ ist nicht für den Helfer freigegeben.",
                bundle: Self.bundle)
        case .loginItemFailed:
            LocalizedStringResource(
                "error.loginItemFailed", defaultValue: "Das Anmeldeobjekt konnte nicht geändert werden.",
                bundle: Self.bundle)
        case .alreadyRunning(let collectionName):
            LocalizedStringResource(
                "error.alreadyRunning", defaultValue: "„\(collectionName)“ wird gerade schon gesichert.",
                bundle: Self.bundle)
        case .cancelled:
            LocalizedStringResource("error.cancelled", defaultValue: "Abgebrochen.", bundle: Self.bundle)
        }
    }

    /// What the user can do about it; `nil` when there is nothing to do.
    public var recovery: LocalizedStringResource? {
        switch self {
        case .sourceMissing:
            LocalizedStringResource(
                "recovery.sourceMissing", defaultValue: "Prüfe, ob die Datei verschoben wurde, und ordne sie neu zu.",
                bundle: Self.bundle)
        case .accessDenied, .fullDiskAccessRequired:
            LocalizedStringResource(
                "recovery.fullDiskAccess",
                defaultValue:
                    "Erteile macselect in Systemeinstellungen → Datenschutz & Sicherheit → Festplattenvollzugriff den Zugriff.",
                bundle: Self.bundle)
        case .invalidRule:
            LocalizedStringResource(
                "recovery.invalidRule", defaultValue: "Korrigiere das Muster im Inspektor.", bundle: Self.bundle)
        case .destinationUnreachable, .networkMountFailed:
            LocalizedStringResource(
                "recovery.destinationUnreachable",
                defaultValue: "Prüfe Netzwerk und Zugangsdaten und versuche es erneut.",
                bundle: Self.bundle)
        case .volumeNotFound:
            LocalizedStringResource(
                "recovery.volumeNotFound", defaultValue: "Schließe das Laufwerk an; der Lauf startet dann von selbst.",
                bundle: Self.bundle)
        case .insufficientSpace:
            LocalizedStringResource(
                "recovery.insufficientSpace",
                defaultValue: "Gib Platz frei oder behalte am Ziel weniger alte Sicherungen.",
                bundle: Self.bundle)
        case .fileTooLargeForFileSystem:
            LocalizedStringResource(
                "recovery.fileTooLarge", defaultValue: "Formatiere den Stick als exFAT oder APFS.", bundle: Self.bundle)
        case .passwordMissing, .passwordIncorrect:
            LocalizedStringResource(
                "recovery.password", defaultValue: "Lege das Passwort in den Einstellungen neu fest.",
                bundle: Self.bundle)
        case .checksumMismatch, .verificationFailed:
            LocalizedStringResource(
                "recovery.checksum",
                defaultValue: "Starte die Sicherung erneut; prüfe bei Wiederholung das Ziellaufwerk.",
                bundle: Self.bundle)
        case .collectionFileCorrupt:
            LocalizedStringResource(
                "recovery.collectionFileCorrupt",
                defaultValue: "macselect hat eine Sicherheitskopie angelegt. Importiere die Sammlung erneut.",
                bundle: Self.bundle)
        case .unsupportedSchemaVersion:
            LocalizedStringResource(
                "recovery.unsupportedSchemaVersion", defaultValue: "Aktualisiere macselect auf diesem Mac.",
                bundle: Self.bundle)
        case .helperNotInstalled, .helperRejected:
            LocalizedStringResource(
                "recovery.helper", defaultValue: "Richte den Helfer in den Einstellungen ein.", bundle: Self.bundle)
        case .alreadyRunning:
            LocalizedStringResource(
                "recovery.alreadyRunning", defaultValue: "Warte, bis die laufende Sicherung fertig ist.",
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
