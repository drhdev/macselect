import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Progress of a collection's run: phase in everyday language, progress bar, files, remaining time and a
/// cancel button; after the run its result with a dismiss button. Reads only `runState`, so a progress update
/// redraws only this view.
struct RunProgressView: View {
    let runState: RunState

    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    @State private var destinationName: String?
    /// Collection waiting for its password after "Try Again".
    @State private var passwordPromptCollection: BackupCollection?

    var body: some View {
        if let progress = runState.progress {
            if let outcome = progress.outcome {
                result(outcome)
            } else {
                running(progress)
                    .task(id: progress.destinationID) {
                        await loadDestinationName(progress.destinationID)
                    }
            }
        }
    }

    // MARK: Running

    private func running(_ progress: RunProgress) -> some View {
        HStack(spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(RunText.phase(progress.phase, destinationName: destinationName))
                    .font(.callout)
                    .lineLimit(1)
                ProgressView(value: progress.fractionCompleted)
                    .progressViewStyle(.linear)
                    .frame(minWidth: 120, idealWidth: 180, maxWidth: 220)
                    .accessibilityHidden(true)
                if let detail = detail(progress) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Backup in progress", bundle: .module))
            .accessibilityValue(accessibilityValue(progress))

            Button {
                appModel.cancelRun(for: runState.collectionID)
            } label: {
                Label {
                    Text("Cancel Backup", bundle: .module)
                } icon: {
                    Image(systemName: "xmark.circle.fill")
                }
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help(Text("Cancel the backup. Nothing half-finished is left behind.", bundle: .module))
        }
    }

    private func detail(_ progress: RunProgress) -> String? {
        var parts: [String] = []
        if progress.totalFiles > 0 {
            parts.append(
                String(
                    localized: LocalizedStringResource(
                        "\(progress.completedFiles) of \(progress.totalFiles) files", bundle: .macselectUI)))
        } else if progress.totalBytes > 0 {
            parts.append(progress.fractionCompleted.formatted(.percent.precision(.fractionLength(0))))
        }
        if let remaining = RunText.remaining(progress.estimatedRemaining) {
            parts.append(String(localized: LocalizedStringResource("\(remaining) remaining", bundle: .macselectUI)))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func accessibilityValue(_ progress: RunProgress) -> Text {
        let phase = String(localized: RunText.phase(progress.phase, destinationName: destinationName))
        let percent = progress.fractionCompleted.formatted(.percent.precision(.fractionLength(0)))
        return Text(verbatim: [phase, percent, detail(progress)].compactMap(\.self).joined(separator: ", "))
    }

    // MARK: Result

    private func result(_ outcome: RunOutcome) -> some View {
        HStack(spacing: Spacing.small) {
            StatusBadge(outcome.level, text: outcome.label)
            if case .failed(let error) = outcome {
                Text(error.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .help(Text(error.recovery ?? error.message))
            }
            if RunRetry.offersRetry(after: outcome) {
                Button {
                    tryAgain()
                } label: {
                    Text("Try Again", bundle: .module)
                }
                .disabled(!RunRetry(appModel: appModel).canRetry(runState.collectionID))
                .help(Text("Start this backup again", bundle: .module))
            }
            Button {
                appModel.dismissRunResult(for: runState.collectionID)
            } label: {
                Label {
                    Text("Dismiss", bundle: .module)
                } icon: {
                    Image(systemName: "xmark")
                }
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
        }
        .sheet(item: $passwordPromptCollection) { collection in
            RunPasswordPrompt(collection: collection)
        }
    }

    private func tryAgain() {
        if case .needsPassword(let collection) = RunRetry(appModel: appModel).retry(runState.collectionID) {
            passwordPromptCollection = collection
        }
    }

    // MARK: Destination name

    private func loadDestinationName(_ id: DestinationID?) async {
        guard let id,
            let destination = appModel.collections.first(where: { $0.id == runState.collectionID })?
                .destinations.first(where: { $0.id == id })
        else {
            destinationName = nil
            return
        }
        destinationName = await services.destinations.displayName(of: destination)
    }
}

#Preview("Running") {
    let model = AppModel.preview
    let id = SampleCollections.enpass.id
    let state = model.runState(for: id)
    state.progress = RunProgress(
        runID: RunID(), collectionID: id, phase: .copying, completedBytes: 40, totalBytes: 100, completedFiles: 12,
        totalFiles: 30, estimatedRemaining: .seconds(95))
    return RunProgressView(runState: state)
        .environment(model)
        .padding()
}

#Preview("Failed") {
    let model = AppModel.preview
    let id = SampleCollections.enpass.id
    let state = model.runState(for: id)
    state.progress = RunProgress(
        runID: RunID(), collectionID: id, phase: .finished,
        outcome: .failed(.destinationUnreachable(name: "DiskStation")))
    return RunProgressView(runState: state)
        .environment(model)
        .padding()
        .preferredColorScheme(.dark)
}
