import SwiftUI
import UniformTypeIdentifiers

/// Step 2: a large drop area plus suggestion cards, each addable with one click.
struct OnboardingWhatStep: View {
    @Bindable var model: OnboardingModel
    @State private var isTargeted = false
    @State private var isImporterPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            OnboardingStepHeader(
                title: LocalizedStringResource("What should be backed up?", bundle: .macselectUI),
                subtitle: LocalizedStringResource(
                    "Drag files and folders here or pick a suggestion.", bundle: .macselectUI))
            dropArea
            HStack(spacing: Spacing.medium) {
                ForEach(OnboardingSuggestion.allCases) { suggestion in
                    SuggestionCard(
                        suggestion: suggestion, isAvailable: model.isAvailable(suggestion),
                        isAdded: model.isAdded(suggestion)
                    ) {
                        model.toggle(suggestion)
                    }
                }
            }
            if !model.entries.isEmpty {
                List {
                    ForEach(model.entries) { entry in
                        HStack {
                            Label(entry.title, systemImage: entry.symbolName)
                            Spacer()
                            Button {
                                model.remove(entry)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Remove \(entry.title)", bundle: .module))
                        }
                    }
                }
                .frame(minHeight: 80)
            }
        }
        .padding(Spacing.extraLarge)
        .task { await model.loadSuggestionAvailability() }
        .fileImporter(
            isPresented: $isImporterPresented, allowedContentTypes: [.item], allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task { await model.add(urls) }
            }
        }
    }

    private var dropArea: some View {
        Button {
            isImporterPresented = true
        } label: {
            VStack(spacing: Spacing.small) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                Text("Drag files and folders here", bundle: .module)
                    .font(.headline)
                Text("or click to choose", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 110)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6]))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.5))
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task { await model.add(urls) }
            return !urls.isEmpty
        } isTargeted: {
            isTargeted = $0
        }
        .accessibilityLabel(Text("Add files and folders", bundle: .module))
        .accessibilityHint(Text("Opens a file picker. You can also drop files here.", bundle: .module))
    }
}

/// A suggestion card; shows whether it is added with a checkmark and in words.
private struct SuggestionCard: View {
    let suggestion: OnboardingSuggestion
    let isAvailable: Bool
    let isAdded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack {
                    Image(systemName: suggestion.symbolName)
                        .font(.title2)
                        .foregroundStyle(.tint)
                    Spacer()
                    Image(systemName: isAdded ? "checkmark.circle.fill" : "plus.circle")
                        .foregroundStyle(isAdded ? Color.green : Color.secondary)
                }
                .accessibilityHidden(true)
                Text(suggestion.title)
                    .font(.headline)
                Text(
                    isAvailable
                        ? suggestion.detail : LocalizedStringResource("Not found on this Mac", bundle: .macselectUI)
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
            .background(.quaternary.opacity(isAdded ? 1 : 0.5), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isAdded ? .isSelected : [])
        .accessibilityValue(isAdded ? Text("Added", bundle: .module) : Text("Not added", bundle: .module))
    }
}

/// Title and subtitle at the top of a step.
struct OnboardingStepHeader: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.extraSmall) {
            Text(title)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    OnboardingWhatStep(model: OnboardingModel(appModel: .preview))
        .frame(width: 620, height: 460)
        .environment(\.services, .preview)
}
