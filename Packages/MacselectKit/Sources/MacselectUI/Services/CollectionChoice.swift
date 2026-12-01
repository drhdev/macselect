import Foundation
import MacselectModel

/// Which collection files from outside the window go to (concept §6.4: "choose which collection they should
/// go to"). Pure, so the decision is testable without menus.
public enum CollectionChoice: Equatable {
    /// There is no collection yet; the user has to create one in the window first.
    case noCollections
    /// Exactly one collection exists; the files go there without asking.
    case only(CollectionID)
    /// Several collections exist; the user picks one. Sorted by name, the selected one marked.
    case ask(options: [Option])

    /// One entry of the chooser menu.
    public struct Option: Equatable, Identifiable {
        public var id: CollectionID
        public var name: String
        /// The collection currently selected in the window, shown with a check mark.
        public var isSelected: Bool
    }

    /// Decides for the given collections and window selection.
    public static func make(collections: [BackupCollection], selectedID: CollectionID?) -> CollectionChoice {
        switch collections.count {
        case 0:
            return .noCollections
        case 1:
            return .only(collections[0].id)
        default:
            let sorted = collections.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return .ask(
                options: sorted.map { Option(id: $0.id, name: $0.name, isSelected: $0.id == selectedID) })
        }
    }
}
