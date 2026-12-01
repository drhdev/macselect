import MacselectPorts
import SwiftUI

/// Step 3: discovered destinations as tiles – connected drives, NAS on the network, "Choose Folder…".
struct OnboardingDestinationStep: View {
    @Bindable var model: OnboardingModel
    @State private var isFolderPickerPresented = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: Spacing.medium)]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            OnboardingStepHeader(
                title: LocalizedStringResource("Where should the backups go?", bundle: .macselectUI),
                subtitle: LocalizedStringResource(
                    "Pick a drive, a NAS on your network or any folder. You can add more later.", bundle: .macselectUI))
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.medium) {
                    ForEach(model.volumes) { volume in
                        DestinationTile(
                            title: volume.name,
                            subtitle: volume.isRemovable
                                ? LocalizedStringResource("Connected drive", bundle: .macselectUI)
                                : LocalizedStringResource("External drive", bundle: .macselectUI),
                            symbolName: volume.isRemovable ? "externaldrive.fill" : "externaldrive",
                            isSelected: model.destinationChoice == .volume(volume)
                        ) { model.destinationChoice = .volume(volume) }
                    }
                    ForEach(model.servers) { server in
                        DestinationTile(
                            title: server.name,
                            subtitle: LocalizedStringResource("Found on the network", bundle: .macselectUI),
                            symbolName: "server.rack", isSelected: model.destinationChoice == .server(server)
                        ) { model.destinationChoice = .server(server) }
                    }
                    DestinationTile(
                        title: folderTitle,
                        subtitle: LocalizedStringResource("Any folder on this Mac", bundle: .macselectUI),
                        symbolName: "folder.badge.plus", isSelected: isFolderChosen
                    ) { isFolderPickerPresented = true }
                }
            }
            if model.destinationChoice?.requiresShareName == true {
                Form {
                    TextField(text: $model.shareName, prompt: Text(verbatim: "backup")) {
                        Text("Shared folder", bundle: .module)
                    }
                    TextField(text: $model.shareUsername) {
                        Text("User name", bundle: .module)
                    }
                    .textContentType(.username)
                    SecureField(text: $model.sharePassword) {
                        Text("Password for the NAS", bundle: .module)
                    }
                    .textContentType(.password)
                }
                .formStyle(.grouped)
                .frame(maxHeight: 170)
            }
        }
        .padding(Spacing.extraLarge)
        .task { await model.loadVolumes() }
        .task { await model.observeServers() }
        .fileImporter(isPresented: $isFolderPickerPresented, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.destinationChoice = .folder(url) }
        }
    }

    private var isFolderChosen: Bool {
        if case .folder = model.destinationChoice { return true }
        return false
    }

    private var folderTitle: String {
        if case .folder(let url) = model.destinationChoice { return url.lastPathComponent }
        return String(localized: LocalizedStringResource("Choose Folder…", bundle: .macselectUI))
    }
}

/// A selectable destination tile; selection is shown with a checkmark and announced as selected.
private struct DestinationTile: View {
    let title: String
    let subtitle: LocalizedStringResource
    let symbolName: String
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack {
                    Image(systemName: symbolName)
                        .font(.title2)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                    }
                }
                .accessibilityHidden(true)
                Text(verbatim: title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
            .background(.quaternary.opacity(isSelected ? 1 : 0.5), in: .rect(cornerRadius: 10))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    OnboardingDestinationStep(model: OnboardingModel(appModel: .preview))
        .frame(width: 620, height: 460)
        .environment(\.services, .preview)
}
