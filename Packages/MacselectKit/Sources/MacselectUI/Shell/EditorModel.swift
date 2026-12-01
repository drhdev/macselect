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

    /// The pane that has the keyboard focus; its header is tinted and `Tab` switches (concept 6.0, D3).
    public enum Pane: Hashable, Sendable {
        case source
        case target
    }

    // MARK: Collection being edited
    /// Working copy of the selected collection; saved through `CollectionStoring`.
    public var collection: BackupCollection?
    /// Latest resolution of `collection`, recomputed debounced.
    public var resolved: ResolvedCollection?
    public var isResolving = false
    @ObservationIgnored public var resolveTask: Task<Void, Never>?

    /// One tab of the source pane with its own folder and back/forward history (concept §6.2).
    public struct SourceTab: Identifiable, Hashable, Sendable {
        public let id: UUID
        public var location: URL
        public var backStack: [URL]
        public var forwardStack: [URL]

        public init(id: UUID = UUID(), location: URL, backStack: [URL] = [], forwardStack: [URL] = []) {
            self.id = id
            self.location = location
            self.backStack = backStack
            self.forwardStack = forwardStack
        }
    }

    // MARK: Source pane
    /// All source tabs in display order; never empty (the tab methods in `EditorModel+Source.swift` keep
    /// at least one).
    public internal(set) var sourceTabs: [SourceTab]
    /// The tab whose folder is visible.
    public internal(set) var activeSourceTabID: SourceTab.ID
    public var sourceContents: [FileItem] = []
    public var sourceSelection: Set<URL> = []
    public var sourceViewStyle: SourceViewStyle = .list
    public var showHiddenFiles = false
    /// Filter of the filter bar: text, which matches count ("filter scope") and its numbers. Kept here so
    /// it survives the source pane being rebuilt.
    var sourceFilter = SourceFilter(text: "")
    public var isGoToFolderPresented = false
    public var sourceError: MacselectError?
    /// Text of the source search field; empty means no search (D3).
    public var sourceSearchText = ""
    /// Matches of the running or finished search below the visible folder, capped by D3.
    public var sourceSearchResults: [FileItem] = []
    public var isSearchingSource = false

    // MARK: Target pane
    public var targetSelection: Set<NodeID> = []
    public var expandedFolderIDs: Set<NodeID> = []
    public var renamingNodeID: NodeID?
    public var ruleSuggestion: RuleSuggestion?
    /// Node whose source is being reassigned ("Neu zuordnen…").
    public var reassigningNodeID: NodeID?
    /// Dropped entries that need root and are not approved for the helper yet; shown once as a notice (D3).
    public var unapprovedRootFiles: [URL]?

    // MARK: Shared
    public var activePane: Pane = .source
    public var highlightedSourceURLs: Set<URL> = []
    public var highlightedNodeIDs: Set<NodeID> = []
    public var isInspectorPresented = false
    public var splitOrientation: AppSettings.SplitOrientation = .sideBySide
    /// The window's undo manager, set by the shell from the environment.
    @ObservationIgnored public weak var undoManager: UndoManager?

    public init(sourceLocation: URL) {
        let tab = SourceTab(location: sourceLocation)
        sourceTabs = [tab]
        activeSourceTabID = tab.id
    }

    // MARK: Active tab

    /// Index of the active tab in `sourceTabs`.
    private var activeSourceTabIndex: Int {
        sourceTabs.firstIndex { $0.id == activeSourceTabID } ?? 0
    }

    /// The tab whose folder is visible.
    public var activeSourceTab: SourceTab { sourceTabs[activeSourceTabIndex] }

    /// Folder of the active tab.
    public var sourceLocation: URL {
        get { activeSourceTab.location }
        set { sourceTabs[activeSourceTabIndex].location = newValue }
    }

    /// Back history of the active tab.
    public var sourceBackStack: [URL] {
        get { activeSourceTab.backStack }
        set { sourceTabs[activeSourceTabIndex].backStack = newValue }
    }

    /// Forward history of the active tab.
    public var sourceForwardStack: [URL] {
        get { activeSourceTab.forwardStack }
        set { sourceTabs[activeSourceTabIndex].forwardStack = newValue }
    }

    /// Text of the filter field.
    public var filterText: String {
        get { sourceFilter.text }
        set { sourceFilter.text = newValue }
    }

}
