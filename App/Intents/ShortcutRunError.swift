import AppIntents
import Foundation
import MacselectModel
import MacselectUI

/// Errors of the Shortcuts action in plain language, each with what to do (CLAUDE.md §3).
nonisolated enum ShortcutRunError: Error, CustomLocalizedStringResourceConvertible {
    case collectionNotFound
    case asksForPassword(collectionName: String)
    case noDestinations(collectionName: String)
    case alreadyRunning(collectionName: String)
    case failed(collectionName: String, message: LocalizedStringResource)
    case cancelled(collectionName: String)

    init(_ refusal: AppModel.ShortcutRunRefusal) {
        switch refusal {
        case .collectionNotFound: self = .collectionNotFound
        case .asksForPassword(let name): self = .asksForPassword(collectionName: name)
        case .noDestinations(let name): self = .noDestinations(collectionName: name)
        case .alreadyRunning(let name): self = .alreadyRunning(collectionName: name)
        }
    }

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .collectionNotFound:
            "This collection no longer exists. Choose another collection in the shortcut."
        case .asksForPassword(let name):
            "“\(name)” asks for the password on every backup, which Shortcuts cannot do. Start it in macselect, or store the password in the keychain."
        case .noDestinations(let name):
            "“\(name)” has no destination yet. Add one in macselect under “Where?”."
        case .alreadyRunning(let name):
            "“\(name)” is being backed up right now. Try again when it has finished."
        case .failed(let name, let message):
            "The backup of “\(name)” failed: \(message)"
        case .cancelled(let name):
            "The backup of “\(name)” was cancelled."
        }
    }
}
