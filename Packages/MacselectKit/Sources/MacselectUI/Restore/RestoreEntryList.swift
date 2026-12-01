import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Manifest of an opened image: summary, searchable table, "Show in Finder", "Restore" and "Restore To…".
struct RestoreEntryList: View {
    @Bindable var model: RestoreModel
    let opened: RestoreModel.OpenedImage
    /// Asks for a folder, then restores the selection into it.
    let restoreInto: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            summary
                .padding(Spacing.medium)
            Divider()
            Table(model.rows, selection: $model.selection) {
                TableColumn(Text("File", bundle: .module)) { row in
                    Text(verbatim: row.entry.targetPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                TableColumn(Text("Original Location", bundle: .module)) { row in
                    Text(verbatim: row.entry.originalPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
                TableColumn(Text("Size", bundle: .module)) { row in
                    Text(row.entry.size, format: .byteCount(style: .file))
                        .monospacedDigit()
                }
                .width(min: 70, ideal: 80, max: 110)
                TableColumn(Text("Modified", bundle: .module)) { row in
                    if let date = row.entry.modificationDate {
                        Text(date, format: .dateTime.year().month().day().hour().minute())
                    }
                }
                .width(min: 110, ideal: 140, max: 180)
            }
            .contextMenu(forSelectionType: RestoreModel.Row.ID.self) { ids in
                let entries = entries(for: ids)
                Button {
                    FinderReveal.reveal(model.imageURLs(of: entries))
                } label: {
                    Text("Show in Finder", bundle: .module)
                }
                Button {
                    Task { await model.restore(entries) }
                } label: {
                    Text("Restore", bundle: .module)
                }
            } primaryAction: { ids in
                FinderReveal.reveal(model.imageURLs(of: entries(for: ids)))
            }
            .overlay {
                if model.rows.isEmpty {
                    ContentUnavailableView.search(text: model.searchText)
                }
            }
            Divider()
            actionBar
                .padding(Spacing.medium)
        }
        .searchable(text: $model.searchText, prompt: Text("Search files", bundle: .module))
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                Text(verbatim: opened.manifest.collectionName)
                    .font(.headline)
                Text(
                    "Created \(opened.manifest.createdAt.formatted(date: .abbreviated, time: .shortened)) on \(opened.manifest.hostName)",
                    bundle: .module
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(passwordNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(opened.manifest.entries.count) files", bundle: .module)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var passwordNote: LocalizedStringResource {
        let version = opened.manifest.password.version
        switch opened.manifest.password.ref {
        case .default:
            return LocalizedStringResource(
                "Protected with the default password, version \(version)", bundle: .macselectUI)
        case .collection:
            return LocalizedStringResource(
                "Protected with the collection's own password, version \(version)", bundle: .macselectUI)
        }
    }

    private var actionBar: some View {
        HStack {
            if !model.restoredURLs.isEmpty {
                Button {
                    FinderReveal.reveal(model.restoredURLs)
                } label: {
                    Label {
                        Text("Restored \(model.restoredURLs.count) files – Show", bundle: .module)
                    } icon: {
                        Image(systemName: StatusLevel.ok.symbolName)
                            .foregroundStyle(StatusLevel.ok.tint)
                    }
                }
                .buttonStyle(.link)
            }
            if model.isWorking {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(Text("Restoring files", bundle: .module))
            }
            Spacer()
            Button {
                Task { await model.close() }
            } label: {
                Text("Close Image", bundle: .module)
            }
            Button {
                FinderReveal.reveal(model.imageURLs(of: model.selectedEntries))
            } label: {
                Text("Show in Finder", bundle: .module)
            }
            .disabled(model.selection.isEmpty)
            Button(action: restoreInto) {
                Text("Restore To…", bundle: .module)
            }
            .disabled(model.selection.isEmpty || model.isWorking)
            Button {
                Task { await model.restore(model.selectedEntries) }
            } label: {
                Text("Restore", bundle: .module)
            }
            .keyboardShortcut(.defaultAction)
            .disabled(model.selection.isEmpty || model.isWorking)
            .accessibilityHint(Text("Copies the selected files back to their original location.", bundle: .module))
        }
    }

    private func entries(for ids: Set<RestoreModel.Row.ID>) -> [ManifestEntry] {
        model.rows.filter { ids.contains($0.id) }.map(\.entry)
    }
}

#Preview {
    let manifest = Manifest(
        collectionID: SampleCollections.enpass.id, collectionName: "Enpass", runID: RunID(), createdAt: .now,
        hostName: "MacBook", appVersion: "1.0", password: PasswordStamp(ref: .default, version: 2),
        entries: [
            ManifestEntry(
                targetPath: "Enpass/vault-2026-11-30.enpassbackup",
                originalPath: "~/Documents/Enpass/Backups/vault-2026-11-30.enpassbackup", size: 2_400_000,
                sha256: "", modificationDate: .now),
            ManifestEntry(
                targetPath: "in.sinew.Enpass-Desktop.plist",
                originalPath: "~/Library/Preferences/in.sinew.Enpass-Desktop.plist", size: 4_096, sha256: "",
                modificationDate: .now),
        ])
    let mounted = MountedImage(
        imageURL: URL(filePath: "/Backups/Enpass.dmg"), mountPoint: URL(filePath: "/Volumes/fake-1"),
        devicePath: "/dev/disk101")
    let opened = RestoreModel.OpenedImage(mounted: mounted, manifest: manifest)
    RestoreEntryList(model: RestoreModel(appModel: .preview, opened: opened), opened: opened, restoreInto: {})
        .frame(width: 720, height: 420)
        .environment(\.services, .preview)
}
