import MacselectModel
import MacselectPorts
import SwiftUI

/// "Always back up only the newest file of this kind?" (concept §6.3), shown after adding a file that belongs
/// to a family of similarly named files. One click turns the item into the suggested rule.
struct RuleSuggestionBanner: View {
    let suggestion: RuleSuggestion

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            Image(systemName: "sparkles")
                .foregroundStyle(.purple)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                Text("Always back up only the newest file of this kind?", bundle: .module)
                    .fontWeight(.medium)
                Text("“\(suggestion.label)” currently matches \(suggestion.matchCount) files.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button {
                        accept()
                    } label: {
                        Text("Create Rule", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        editor.dismissRuleSuggestion()
                    } label: {
                        Text("Not Now", bundle: .module)
                    }
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.medium)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .padding([.horizontal, .top], Spacing.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Rule suggestion", bundle: .module))
    }

    private func accept() {
        do {
            try editor.acceptRuleSuggestion(using: services.treeEditor, home: services.paths.userHome)
        } catch {
            appModel.presentedError = error
        }
    }
}

#Preview {
    RuleSuggestionBanner(suggestion: EditorModel.previewRuleSuggestion)
        .targetPreviewEnvironment(.targetPreview())
        .frame(width: 420)
}
