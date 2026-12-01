import AppIntents
import Foundation
import MacselectModel
import MacselectUI

/// A collection as Shortcuts sees it: identified by its stable ID, shown with its name.
nonisolated struct CollectionEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Collection"),
        numericFormat: LocalizedStringResource("\(placeholder: .int) collections"))
    static let defaultQuery = CollectionEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }

    init(_ collection: BackupCollection) {
        self.init(id: collection.id.rawValue, name: collection.name)
    }

    var collectionID: CollectionID { CollectionID(id) }
}

/// Finds collections by ID, lists them for the picker and searches them by name.
struct CollectionEntityQuery: EntityStringQuery {
    @Dependency private var appModel: AppModel

    func entities(for identifiers: [UUID]) async throws -> [CollectionEntity] {
        let wanted = Set(identifiers)
        return await sortedCollections().filter { wanted.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CollectionEntity] {
        await sortedCollections()
    }

    func entities(matching string: String) async throws -> [CollectionEntity] {
        let needle = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return await sortedCollections() }
        return await sortedCollections().filter {
            $0.name.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    private func sortedCollections() async -> [CollectionEntity] {
        let appModel = appModel
        let collections = await appModel.collectionsForShortcuts()
        return
            collections
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map(CollectionEntity.init)
    }
}
