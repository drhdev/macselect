import SwiftUI

/// Sheet of the "App Settings" card: the apps whose settings file exists on this Mac, each with a checkbox.
struct AppPreferencesPicker: View {
    let candidates: [AppPreferenceCandidate]
    let initialSelection: Set<String>
    let apply: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("Which apps' settings should be backed up?", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            List(candidates) { candidate in
                Toggle(isOn: binding(for: candidate)) {
                    Text(verbatim: candidate.name)
                    Text(verbatim: candidate.path)
                }
            }
            .frame(minHeight: 180)
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                }
                .keyboardShortcut(.cancelAction)
                Button {
                    apply(selection)
                    dismiss()
                } label: {
                    Text("Add", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Spacing.large)
        .frame(width: 380)
        .onAppear { selection = initialSelection.isEmpty ? Set(candidates.map(\.path)) : initialSelection }
    }

    private func binding(for candidate: AppPreferenceCandidate) -> Binding<Bool> {
        Binding(
            get: { selection.contains(candidate.path) },
            set: { isOn in
                if isOn { selection.insert(candidate.path) } else { selection.remove(candidate.path) }
            })
    }
}

#Preview {
    AppPreferencesPicker(
        candidates: Array(AppPreferenceCandidate.all.prefix(4)), initialSelection: [], apply: { _ in })
}
