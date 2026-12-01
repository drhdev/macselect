import MacselectModel
import SwiftUI

/// Exclude patterns of a folder item or a rule (`*.tmp`, `node_modules`, …) with one-click suggestions.
/// Reports every change through `onChange`, which applies it as one undo step.
struct ExcludePatternEditor: View {
    let patterns: [ExcludePattern]
    let onChange: ([ExcludePattern]) -> Void

    @State private var newPattern = ""

    var body: some View {
        ForEach(patterns, id: \.self) { pattern in
            HStack {
                Text(verbatim: pattern.pattern)
                    .monospaced()
                Spacer()
                Button {
                    onChange(patterns.filter { $0 != pattern })
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("Remove \(pattern.pattern)", bundle: .module))
            }
        }
        HStack {
            TextField(text: $newPattern, prompt: Text(verbatim: "*.log")) {
                Text("New pattern", bundle: .module)
            }
            .editsText()
            .labelsHidden()
            .onSubmit(add)
            .accessibilityLabel(Text("New pattern", bundle: .module))
            Button {
                add()
            } label: {
                Text("Add", bundle: .module)
            }
            .disabled(trimmed.isEmpty)
        }
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                Text("Suggestions", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                SentenceFlowLayout {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            onChange(patterns + [suggestion])
                        } label: {
                            Text(verbatim: suggestion.pattern)
                                .monospaced()
                        }
                        .controlSize(.small)
                        .accessibilityLabel(Text("Exclude \(suggestion.pattern)", bundle: .module))
                    }
                }
            }
        }
    }

    private var trimmed: String { newPattern.trimmingCharacters(in: .whitespaces) }

    private var suggestions: [ExcludePattern] {
        ExcludePattern.suggestedDefaults.filter { !patterns.contains($0) }
    }

    private func add() {
        let pattern = ExcludePattern(trimmed)
        guard !pattern.pattern.isEmpty else { return }
        newPattern = ""
        guard !patterns.contains(pattern) else { return }
        onChange(patterns + [pattern])
    }
}

#Preview {
    @Previewable @State var patterns: [ExcludePattern] = ["*.sock", ".DS_Store"]
    Form {
        Section {
            ExcludePatternEditor(patterns: patterns) { patterns = $0 }
        }
    }
    .formStyle(.grouped)
    .frame(width: 300, height: 300)
}
