import MacselectModel
import SwiftUI

/// Filter bar at the bottom of the source (concept §6.0): name pattern, "only the newest n",
/// "modified in the last X days". Matches are highlighted live; "Turn Filter into Rule →" offers the rule.
struct SourceFilterBar: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @Binding var filter: SourceFilter
    let matchCount: Int

    var body: some View {
        @Bindable var editor = editor
        VStack(alignment: .leading, spacing: Spacing.extraSmall) {
            HStack(spacing: Spacing.small) {
                TextField(
                    text: $editor.filterText, prompt: Text("Name contains or pattern, e.g. *.json", bundle: .module)
                ) {
                    Text("Filter", bundle: .module)
                }
                .textFieldStyle(.roundedBorder)
                .accessibilityHint(Text("Highlights matching files in this folder", bundle: .module))

                Picker(selection: $filter.scope) {
                    Text("All", bundle: .module).tag(SourceFilter.Scope.all)
                    Text("Only Newest", bundle: .module).tag(SourceFilter.Scope.newest)
                    Text("Modified Within", bundle: .module).tag(SourceFilter.Scope.modifiedWithin)
                } label: {
                    Text("Which Files", bundle: .module)
                }
                .labelsHidden()
                .fixedSize()

                switch filter.scope {
                case .all:
                    EmptyView()
                case .newest:
                    Stepper(value: $filter.newestCount, in: 1...99) {
                        Text(filter.newestCount, format: .number).monospacedDigit()
                    }
                    .accessibilityLabel(Text("Number of newest files", bundle: .module))
                    .accessibilityValue(Text(filter.newestCount, format: .number))
                    .fixedSize()
                case .modifiedWithin:
                    Stepper(value: $filter.days, in: 1...3650) {
                        Text("^[\(filter.days) day](inflect: true)", bundle: .module).monospacedDigit()
                    }
                    .accessibilityLabel(Text("Days", bundle: .module))
                    .accessibilityValue(Text("^[\(filter.days) day](inflect: true)", bundle: .module))
                    .fixedSize()
                }
            }

            HStack {
                if filter.isActive {
                    Text("^[\(matchCount) match](inflect: true)", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    editor.turnFilterIntoRule(
                        filter, home: services.paths.userHome, now: services.clock.now,
                        suggester: services.ruleSuggester)
                } label: {
                    Text("Turn Filter into Rule →", bundle: .module)
                }
                .disabled(!editor.canTurnIntoRule(filter))
                .help(Text("Adds a rule that picks these files anew on every backup", bundle: .module))
            }
        }
        .controlSize(.small)
        .padding(Spacing.small)
        .onChange(of: editor.filterText, initial: true) { _, text in
            filter.text = text
        }
    }
}

#Preview(traits: .sourceBrowser) {
    @Previewable @State var filter = SourceFilter(text: "", scope: .newest)
    SourceFilterBar(filter: $filter, matchCount: 1)
        .frame(width: 480)
}
