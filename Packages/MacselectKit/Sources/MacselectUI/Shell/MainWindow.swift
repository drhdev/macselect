import SwiftUI

/// The main window: sidebar, header, two-pane editor and inspector.
public struct MainWindow: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.undoManager) private var undoManager
    @State private var editor: EditorModel
    @State private var isOnboardingPresented = false

    public init(home: URL) {
        _editor = State(initialValue: EditorModel(sourceLocation: home))
    }

    public var body: some View {
        @Bindable var editor = editor
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(
                    min: Spacing.sidebarWidth.lowerBound, ideal: 220, max: Spacing.sidebarWidth.upperBound)
        } detail: {
            detail
                .inspector(isPresented: $editor.isInspectorPresented) {
                    InspectorView()
                }
        }
        .environment(editor)
        .task {
            appModel.openEditor = editor
            if !appModel.isLoaded { await appModel.load() }
            editor.splitOrientation = appModel.settings.splitOrientation
            isOnboardingPresented = !appModel.settings.onboardingCompleted
        }
        .onChange(of: undoManager, initial: true) { _, manager in
            editor.undoManager = manager
        }
        .onChange(of: appModel.selectedCollectionID, initial: true) {
            editor.collection = appModel.selectedCollection
            editor.resolved = nil
        }
        .sheet(isPresented: $isOnboardingPresented) {
            OnboardingView()
                .presentsModally()
        }
    }

    @ViewBuilder private var detail: some View {
        if editor.collection != nil {
            VStack(spacing: 0) {
                HeaderBar()
                Divider()
                EditorSplitView()
            }
        } else {
            ContentUnavailableView {
                Label {
                    Text("No Collection Selected", bundle: .module)
                } icon: {
                    Image(systemName: "archivebox")
                }
            } description: {
                Text("Choose a collection on the left or create a new one.", bundle: .module)
            }
        }
    }
}

#Preview {
    MainWindow(home: ServiceContainer.preview.paths.userHome)
        .environment(AppModel.preview)
        .frame(width: 1000, height: 640)
}
