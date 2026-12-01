import Foundation
import MacselectModel
import MacselectTestSupport
import SwiftUI

/// Details of one run: result, destinations and missing entries (concept §4.7).
struct RunRecordDetail: View {
    let record: RunRecord
    let collection: BackupCollection?
    let home: URL
    /// "Try Again" for a failed run; `nil` hides the button, e.g. when the collection no longer exists.
    var tryAgain: TryAgain?

    /// The "Try Again" action and whether it can run right now (not while the collection is running).
    struct TryAgain {
        var isEnabled: Bool
        var action: () -> Void
    }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    StatusBadge(record.outcome.level, text: record.outcome.label)
                } label: {
                    Text("Result", bundle: .module)
                }
                if case .failed(let error) = record.outcome {
                    VStack(alignment: .leading) {
                        Text(error.message)
                        if let recovery = error.recovery {
                            Text(recovery)
                                .foregroundStyle(.secondary)
                        }
                        if let tryAgain {
                            Button(action: tryAgain.action) {
                                Text("Try Again", bundle: .module)
                            }
                            .disabled(!tryAgain.isEnabled)
                            .help(Text("Start this backup again", bundle: .module))
                        }
                    }
                }
                LabeledContent {
                    Text(record.startedAt.formatted(date: .complete, time: .shortened))
                } label: {
                    Text("Started", bundle: .module)
                }
                LabeledContent {
                    Text(RunText.trigger(record.trigger))
                } label: {
                    Text("Started by", bundle: .module)
                }
                LabeledContent {
                    Text(
                        "\(record.fileCount) files · \(record.totalBytes.formatted(.byteCount(style: .file)))",
                        bundle: .module)
                } label: {
                    Text("Content", bundle: .module)
                }
                LabeledContent {
                    Text(RunText.duration(record.duration))
                } label: {
                    Text("Duration", bundle: .module)
                }
            }
            Section {
                ForEach(record.destinations, id: \.destinationID) { result in
                    destinationRow(result)
                }
            } header: {
                Text("Destinations", bundle: .module)
            }
            if !record.issues.isEmpty {
                Section {
                    ForEach(record.issues, id: \.self) { issue in
                        LabeledContent {
                            StatusBadge(issue.status.level, text: issue.status.label)
                        } label: {
                            Text(issue.path)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                } header: {
                    Text("Missing or stale entries", bundle: .module)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func destinationRow(_ result: RunRecord.DestinationResult) -> some View {
        LabeledContent {
            switch result.outcome {
            case .written(let fileName, let bytes):
                StatusBadge(.ok, text: LocalizedStringResource("Written", bundle: .macselectUI))
                    .help(Text(verbatim: "\(fileName) · \(bytes.formatted(.byteCount(style: .file)))"))
            case .skipped:
                StatusBadge(.info, text: LocalizedStringResource("Skipped", bundle: .macselectUI))
            case .failed(let error):
                StatusBadge(.error, text: error.message)
            }
        } label: {
            Text(HistoryText.destinationName(result.destinationID, in: collection, home: home))
        }
    }
}

/// Texts of the history views.
enum HistoryText {
    /// Name of a destination of a run; destinations removed since then get a generic name.
    static func destinationName(_ id: DestinationID, in collection: BackupCollection?, home: URL) -> String {
        if let destination = collection?.destinations.first(where: { $0.id == id }) {
            return FrameText.destinationName(destination, home: home)
        }
        return String(localized: LocalizedStringResource("Removed destination", bundle: .macselectUI))
    }

    /// The destination column of the history table.
    static func destinationsSummary(_ record: RunRecord, collection: BackupCollection?, home: URL) -> String {
        record.destinations.map { destinationName($0.destinationID, in: collection, home: home) }
            .joined(separator: ", ")
    }
}

#Preview {
    let collection = SampleCollections.enpass
    let record = RunRecord(
        id: RunID(), collectionID: collection.id, trigger: .schedule, startedAt: .now.addingTimeInterval(-3600),
        finishedAt: .now.addingTimeInterval(-3540), outcome: .succeededWithWarnings, fileCount: 4,
        totalBytes: 3_400_000,
        destinations: collection.destinations.map {
            RunRecord.DestinationResult(
                destinationID: $0.id, outcome: .written(fileName: "Enpass.dmg", bytes: 3_000_000))
        },
        issues: [NodeIssue(nodeID: NodeID(), status: .stale(days: 40), path: "~/Documents/Enpass/Backups")],
        password: PasswordStamp(ref: .default, version: 1))
    return RunRecordDetail(record: record, collection: collection, home: URL(filePath: "/Users/preview"))
        .frame(width: 420, height: 480)
}

#Preview("Failed") {
    let collection = SampleCollections.enpass
    let record = RunRecord(
        id: RunID(), collectionID: collection.id, trigger: .schedule, startedAt: .now.addingTimeInterval(-3600),
        finishedAt: .now.addingTimeInterval(-3590), outcome: .failed(.destinationUnreachable(name: "DiskStation")),
        fileCount: 0, totalBytes: 0, destinations: [], issues: [], password: PasswordStamp(ref: .default, version: 1))
    return RunRecordDetail(
        record: record, collection: collection, home: URL(filePath: "/Users/preview"),
        tryAgain: RunRecordDetail.TryAgain(isEnabled: true) {}
    )
    .frame(width: 420, height: 360)
    .preferredColorScheme(.dark)
}
