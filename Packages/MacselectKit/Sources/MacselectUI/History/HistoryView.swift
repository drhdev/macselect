import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The history window: all runs of a collection with time, trigger, destination, files, size, duration and
/// result (concept §4.7). The table is lazy and the store is read page by page.
struct HistoryView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    @State private var model = HistoryModel()
    @State private var collectionID: CollectionID?
    @State private var selection: RunID?
    /// Collection waiting for its password after "Try Again".
    @State private var passwordPromptCollection: BackupCollection?

    var body: some View {
        HSplitView {
            table
                .frame(minWidth: 520)
            detail
                .frame(minWidth: 260, idealWidth: 320)
        }
        .frame(minWidth: 800, minHeight: 360)
        .toolbar {
            ToolbarItem(placement: .principal) {
                collectionPicker
            }
        }
        .navigationTitle(Text("History", bundle: .module))
        .onAppear {
            if collectionID == nil { collectionID = appModel.selectedCollectionID ?? appModel.collections.first?.id }
        }
        .task(id: reloadKey) {
            await model.load(collectionID, from: services.history)
        }
        .sheet(item: $passwordPromptCollection) { collection in
            RunPasswordPrompt(collection: collection)
        }
    }

    /// Reloads when the collection changes or one of its runs finishes.
    private var reloadKey: ReloadKey {
        ReloadKey(
            collectionID: collectionID, lastRecordID: collectionID.flatMap { appModel.runState(for: $0).lastRecord?.id }
        )
    }

    private struct ReloadKey: Hashable {
        var collectionID: CollectionID?
        var lastRecordID: RunID?
    }

    private var collection: BackupCollection? {
        appModel.collections.first { $0.id == collectionID }
    }

    // MARK: Parts

    private var collectionPicker: some View {
        Picker(selection: $collectionID) {
            ForEach(appModel.collections) { collection in
                Text(collection.name).tag(CollectionID?.some(collection.id))
            }
        } label: {
            Text("Collection", bundle: .module)
        }
        .fixedSize()
    }

    @ViewBuilder private var table: some View {
        if model.records.isEmpty && !model.isLoading {
            ContentUnavailableView {
                Label {
                    Text("No Backups Yet", bundle: .module)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
            } description: {
                if let error = model.error {
                    Text(error.message)
                } else {
                    Text("Runs of this collection appear here.", bundle: .module)
                }
            }
        } else {
            VStack(spacing: 0) {
                recordsTable
                if model.canLoadMore {
                    Divider()
                    Button {
                        Task { await model.loadMore(from: services.history) }
                    } label: {
                        Text("Show Older Runs", bundle: .module)
                    }
                    .padding(Spacing.small)
                }
            }
        }
    }

    private var recordsTable: some View {
        Table(model.records, selection: $selection) {
            TableColumn(Text("Started", bundle: .module)) { record in
                Text(record.startedAt.formatted(date: .abbreviated, time: .shortened))
            }
            TableColumn(Text("Result", bundle: .module)) { record in
                StatusBadge(record.outcome.level, text: record.outcome.label)
            }
            TableColumn(Text("Started by", bundle: .module)) { record in
                Text(RunText.trigger(record.trigger))
            }
            TableColumn(Text("Destination", bundle: .module)) { record in
                Text(HistoryText.destinationsSummary(record, collection: collection, home: services.paths.userHome))
                    .lineLimit(1)
            }
            TableColumn(Text("Files", bundle: .module)) { record in
                Text(record.fileCount, format: .number)
                    .monospacedDigit()
            }
            TableColumn(Text("Size", bundle: .module)) { record in
                Text(record.totalBytes.formatted(.byteCount(style: .file)))
                    .monospacedDigit()
            }
            TableColumn(Text("Duration", bundle: .module)) { record in
                Text(RunText.duration(record.duration))
                    .monospacedDigit()
            }
            TableColumn(Text("Missing", bundle: .module)) { record in
                Text(record.issues.count, format: .number)
                    .monospacedDigit()
            }
        }
        .contextMenu(forSelectionType: RunID.self) { ids in
            if let id = ids.first, ids.count == 1, let record = model.record(id), let tryAgain = tryAgain(for: record) {
                Button(action: tryAgain.action) {
                    Text("Try Again", bundle: .module)
                }
                .disabled(!tryAgain.isEnabled)
            }
        }
    }

    // MARK: Try Again

    /// "Try Again" for a failed run of a collection that still exists.
    private func tryAgain(for record: RunRecord) -> RunRecordDetail.TryAgain? {
        guard RunRetry.offersRetry(after: record.outcome),
            appModel.collections.contains(where: { $0.id == record.collectionID })
        else { return nil }
        let retry = RunRetry(appModel: appModel)
        let id = record.collectionID
        return RunRecordDetail.TryAgain(isEnabled: retry.canRetry(id)) {
            if case .needsPassword(let collection) = retry.retry(id) {
                passwordPromptCollection = collection
            }
        }
    }

    @ViewBuilder private var detail: some View {
        if let record = model.record(selection) {
            RunRecordDetail(
                record: record, collection: collection, home: services.paths.userHome, tryAgain: tryAgain(for: record))
        } else {
            ContentUnavailableView {
                Text("No Run Selected", bundle: .module)
            } description: {
                Text("Select a run to see its details.", bundle: .module)
            }
        }
    }
}

#Preview {
    let collection = SampleCollections.enpass
    let records = (0..<30).map { index in
        RunRecord(
            id: RunID(), collectionID: collection.id, trigger: index.isMultiple(of: 3) ? .manual : .schedule,
            startedAt: .now.addingTimeInterval(Double(-index) * 86_400),
            finishedAt: .now.addingTimeInterval(Double(-index) * 86_400 + 75),
            outcome: index == 2 ? .failed(.destinationUnreachable(name: "NAS")) : .succeeded, fileCount: 12,
            totalBytes: 3_400_000, destinations: [], issues: [], password: PasswordStamp(ref: .default, version: 1))
    }
    var services = ServiceContainer.preview
    services.history = InMemoryHistoryStore(records: records)
    let model = AppModel(services: services)
    model.replaceCollections(SampleCollections.all)
    model.selectedCollectionID = collection.id
    return HistoryView()
        .environment(model)
        .environment(\.services, services)
        .frame(width: 960, height: 480)
}
