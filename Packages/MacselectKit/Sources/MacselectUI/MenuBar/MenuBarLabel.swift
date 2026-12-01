import SwiftUI

/// Template symbol of the menu bar extra. It shows the overall status ("Is my backup up to date?" with
/// zero clicks, concept §6.3) through a static SF Symbol; there is no permanent animation (CLAUDE.md §3b).
///
/// The shell currently creates the label without environment; then the neutral symbol is shown.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var appModel: AppModel?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let level = overallLevel
        Image(systemName: MenuBarStatus.symbolName(for: level))
            .renderingMode(.template)
            .accessibilityLabel(Text(verbatim: "macselect"))
            .accessibilityValue(Text(level?.label ?? StatusLevel.info.label))
            // The label exists for the whole app lifetime, unlike any window: it lends its `openWindow`.
            .onAppear {
                let openWindow = openWindow
                appModel?.setMainWindowOpener { openWindow(id: WindowID.main) }
            }
    }

    private var overallLevel: StatusLevel? {
        guard let appModel else { return nil }
        let statuses = appModel.collections.map { MenuBarStatus(runState: appModel.runState(for: $0.id)) }
        return MenuBarStatus.overallLevel(of: statuses)
    }
}

#Preview {
    HStack {
        MenuBarLabel()
        MenuBarLabel()
            .environment(AppModel.preview)
    }
    .padding()
    .environment(\.services, .preview)
}
