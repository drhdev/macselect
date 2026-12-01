import MacselectModel
import SwiftUI

/// Shown during "Reassign…": the user picks the new location on the left and assigns it, or drops it here.
struct ReassignBanner: View {
    let nodeName: String

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            Image(systemName: "arrow.triangle.branch")
                .foregroundStyle(.orange)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                Text("Choose the new location of “\(nodeName)” on the left.", bundle: .module)
                    .fontWeight(.medium)
                Text("Select it in the source and click Assign, or drag it here.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button {
                        assignSelection()
                    } label: {
                        Text("Assign Selected", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(editor.sourceSelection.count != 1)
                    Button(role: .cancel) {
                        editor.cancelReassigning()
                    } label: {
                        Text("Cancel", bundle: .module)
                    }
                    .keyboardShortcut(.cancelAction)
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.medium)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .padding([.horizontal, .top], Spacing.small)
        .dropDestination(for: TargetDropItem.self) { items, _ in
            guard let url = items.compactMap(\.fileURL).first else { return false }
            reassign { editor, services throws(MacselectError) in
                try await editor.completeReassigning(with: url, services: services)
            }
            return true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Reassign", bundle: .module))
    }

    private func assignSelection() {
        reassign { editor, services throws(MacselectError) in
            try await editor.reassignToSourceSelection(services: services)
        }
    }

    private func reassign(
        _ operation: @escaping (EditorModel, ServiceContainer) async throws(MacselectError) -> Void
    ) {
        let editor = editor
        let appModel = appModel
        let services = services
        Task {
            do throws(MacselectError) {
                try await operation(editor, services)
            } catch {
                appModel.presentedError = error
            }
        }
    }
}

#Preview {
    ReassignBanner(nodeName: ".zshrc")
        .targetPreviewEnvironment(.targetPreview())
        .frame(width: 420)
}
