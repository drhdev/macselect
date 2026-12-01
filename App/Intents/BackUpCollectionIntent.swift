import AppIntents
import Foundation
import MacselectModel
import MacselectUI

/// Shortcuts action "Back Up Collection" (concept §4.6). Starts the same run as "Back Up Now" with the
/// trigger `shortcut`; window and menu bar show its progress. Optionally waits for the result, so a shortcut
/// can react to a failed backup.
struct BackUpCollectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Back Up Collection"
    static let description = IntentDescription(
        "Backs up a macselect collection to its destinations, like “Back Up Now”.")

    @Parameter(title: "Collection")
    var collection: CollectionEntity

    @Parameter(
        title: "Wait Until Finished",
        description: "Waits for the backup to end and fails the shortcut if the backup fails.", default: true)
    var waitsUntilFinished: Bool

    @Dependency private var appModel: AppModel

    static var parameterSummary: some ParameterSummary {
        Summary("Back up \(\.$collection)") {
            \.$waitsUntilFinished
        }
    }

    init() {}

    init(collection: CollectionEntity, waitsUntilFinished: Bool = true) {
        self.collection = collection
        self.waitsUntilFinished = waitsUntilFinished
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let appModel = appModel
        let id = collection.collectionID
        let name = collection.name
        let task: Task<Void, Never>
        do {
            task = try await appModel.startShortcutRun(for: id)
        } catch {
            throw ShortcutRunError(error)
        }
        guard waitsUntilFinished else {
            return .result(dialog: IntentDialog("Backup of “\(name)” started."))
        }
        await task.value
        switch await appModel.latestOutcome(for: id) {
        case .succeeded:
            return .result(dialog: IntentDialog("“\(name)” is backed up."))
        case .succeededWithWarnings:
            return .result(
                dialog: IntentDialog("“\(name)” is backed up, with warnings. The history in macselect has the details.")
            )
        case .failed(let failure):
            throw ShortcutRunError.failed(collectionName: name, message: failure.message)
        case .cancelled, nil:
            throw ShortcutRunError.cancelled(collectionName: name)
        }
    }
}
