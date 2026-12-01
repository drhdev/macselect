import MacselectModel
import SwiftUI
import UniformTypeIdentifiers

/// The restore window: open a macselect disk image, search its manifest, "Show in Finder" or "Restore".
struct RestoreView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: RestoreModel?

    var body: some View {
        Group {
            if let model {
                RestoreContent(model: model)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .onAppear {
            if model == nil { model = RestoreModel(appModel: appModel) }
        }
        .onDisappear {
            guard let model else { return }
            Task { await model.close() }
        }
    }
}

private struct RestoreContent: View {
    @Bindable var model: RestoreModel
    @State private var isImagePickerPresented = false
    @State private var isFolderPickerPresented = false

    var body: some View {
        Group {
            if let opened = model.opened {
                RestoreEntryList(model: model, opened: opened, restoreInto: { isFolderPickerPresented = true })
            } else if let imageURL = model.imageURL {
                unlockForm(for: imageURL)
            } else {
                emptyState
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isImagePickerPresented = true
                } label: {
                    Label {
                        Text("Open Disk Image…", bundle: .module)
                    } icon: {
                        Image(systemName: "externaldrive.badge.plus")
                    }
                }
                .keyboardShortcut("o")
            }
        }
        .fileImporter(isPresented: $isImagePickerPresented, allowedContentTypes: [.diskImage]) { result in
            if case .success(let url) = result {
                Task { await model.choose(url) }
            }
        }
        .fileImporter(isPresented: $isFolderPickerPresented, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result {
                Task { await model.restore(model.selectedEntries, into: folder) }
            }
        }
        .alert(isPresented: errorBinding, error: model.error) {
            Button {
                model.error = nil
            } label: {
                Text("OK", bundle: .module)
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("Restore from a Backup", bundle: .module)
            } icon: {
                Image(systemName: "arrow.uturn.backward.circle")
            }
        } description: {
            Text("Open a disk image created by macselect to find and restore single files.", bundle: .module)
        } actions: {
            Button {
                isImagePickerPresented = true
            } label: {
                Text("Open Disk Image…", bundle: .module)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func unlockForm(for imageURL: URL) -> some View {
        Form {
            Section {
                LabeledContent {
                    Text(verbatim: imageURL.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } label: {
                    Text("Disk image", bundle: .module)
                }
                SecureField(text: $model.password, prompt: Text("Empty: try the stored passwords", bundle: .module)) {
                    Text("Password", bundle: .module)
                }
                .onSubmit { Task { await model.open() } }
                Text(
                    "macselect tries every stored version of the default password and, when the file name belongs to one of your collections, that collection's own passwords.",
                    bundle: .module
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } footer: {
                HStack {
                    if model.isWorking {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(Text("Opening disk image", bundle: .module))
                    }
                    Spacer()
                    Button {
                        Task { await model.open() }
                    } label: {
                        Text("Open", bundle: .module)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isWorking)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }
}

#Preview {
    RestoreView()
        .environment(AppModel.preview)
        .environment(\.services, .preview)
}
