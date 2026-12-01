import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// Stored state of the two-pane editor of one window. Behavior lives in `EditorModel+Source.swift` (B4)
/// and `EditorModel+Target.swift` (B5).
@Observable
public final class EditorModel {
    public enum SourceViewStyle: String, Hashable, Sendable {
        case list
        case columns
    }

    // MARK: Collection being edited
    /// Working copy of the selected collection; saved through `CollectionStoring`.
    public var collection: BackupCollection?
    /// Latest resolution of `collection`, recomputed debounced.
    public var resolved: ResolvedCollection?
    public var isResolving = false
    @ObservationIgnored public var resolveTask: Task<Void, Never>?

    // MARK: Source pane
    public var sourceLocation: URL
    public var sourceBackStack: [URL] = []
    public var sourceForwardStack: [URL] = []
    /// Additional source tabs; the active location is `sourceLocation`.
    public var sourceTabs: [URL] = []
    public var sourceContents: [FileItem] = []
    public var sourceSelection: Set<URL> = []
    public var sourceViewStyle: SourceViewStyle = .list
    public var showHiddenFiles = false
    public var filterText = ""
    public var isGoToFolderPresented = false
    public var sourceError: MacselectError?

    // MARK: Target pane
    public var targetSelection: Set<NodeID> = []
    public var expandedFolderIDs: Set<NodeID> = []
    public var renamingNodeID: NodeID?
    public var ruleSuggestion: RuleSuggestion?
    /// Node whose source is being reassigned ("Neu zuordnen…").
    public var reassigningNodeID: NodeID?

    // MARK: Shared
    public var highlightedSourceURLs: Set<URL> = []
    public var highlightedNodeIDs: Set<NodeID> = []
    public var isInspectorPresented = false
    public var splitOrientation: AppSettings.SplitOrientation = .sideBySide
    /// The window's undo manager, set by the shell from the environment.
    @ObservationIgnored public weak var undoManager: UndoManager?

    public init(sourceLocation: URL) {
        self.sourceLocation = sourceLocation
    }
}
