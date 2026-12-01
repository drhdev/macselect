import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Sample state for the `#Preview`s of the target pane and the inspector. Previews only (E6).
extension EditorModel {
    /// An editor on the preview services with `collection` open and, optionally, one node selected.
    static func targetPreview(
        _ collection: BackupCollection = SampleCollections.dotfiles, selectFirst kind: TargetPreviewSelection = .none
    ) -> EditorModel {
        let model = EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome)
        model.collection = collection
        model.expandedFolderIDs = Set(collection.tree.compactMap { $0.children == nil ? nil : $0.id })
        let nodes = TargetTreeLookup.allNodes(in: collection.tree)
        let selected = nodes.first { node in
            switch (kind, node) {
            case (.item, .item), (.rule, .rule), (.folder, .folder): true
            default: false
            }
        }
        if let selected { model.targetSelection = [selected.id] }
        return model
    }

    /// A rule suggestion as `RuleSuggesting` would make it for an Enpass export.
    static var previewRuleSuggestion: RuleSuggestion {
        RuleSuggestion(
            label: "Newest Enpass export",
            rule: Rule(
                source: SourceRef(path: "~/Documents/Enpass Exports"), patterns: ["Enpass_*.json"],
                selection: .newest(1)),
            matchCount: 3)
    }
}

/// Which node the preview editor selects.
enum TargetPreviewSelection {
    case none
    case folder
    case item
    case rule
}

extension View {
    /// Injects an app model and the preview services next to `editor`.
    func targetPreviewEnvironment(_ editor: EditorModel) -> some View {
        environment(editor)
            .environment(AppModel.preview)
            .environment(\.services, .preview)
    }
}
