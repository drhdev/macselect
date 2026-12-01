import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The "History" popover in the header: the last few runs and a button to the history window.
struct HistoryPopover: View {
    let collection: BackupCollection

    @Environment(\.services) private var services
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var model = HistoryModel(pageSize: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Recent Backups", bundle: .module)
                .font(.headline)
            if model.records.isEmpty && !model.isLoading {
                Text("No backups yet.", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.records) { record in
                HStack(spacing: Spacing.small) {
                    StatusBadge(record.outcome.level, text: record.outcome.label, showsText: false)
                    VStack(alignment: .leading) {
                        Text(record.startedAt.formatted(.relative(presentation: .named)))
                        Text(
                            "\(HistoryText.destinationsSummary(record, collection: collection, home: services.paths.userHome)) · \(record.totalBytes.formatted(.byteCount(style: .file)))",
                            bundle: .module
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Divider()
            Button {
                openWindow(id: WindowID.history)
                dismiss()
            } label: {
                Text("Show All Backups…", bundle: .module)
            }
            .buttonStyle(.link)
        }
        .padding(Spacing.large)
        .frame(width: 320, alignment: .leading)
        .task(id: collection.id) {
            await model.load(collection.id, from: services.history)
        }
    }
}

#Preview {
    HistoryPopover(collection: SampleCollections.enpass)
}
