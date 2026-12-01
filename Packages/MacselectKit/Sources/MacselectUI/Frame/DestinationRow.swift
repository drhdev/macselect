import MacselectModel
import MacselectTestSupport
import SwiftUI

/// One destination in the "Where" popover: name, retention, the folder and eject option of a drive and the
/// remove button.
struct DestinationRow: View {
    let destination: Destination
    let name: String
    let onChange: (Destination) -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Image(systemName: FrameText.destinationSymbol(destination))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button(role: .destructive, action: onRemove) {
                    Label {
                        Text("Remove Destination", bundle: .module)
                    } icon: {
                        Image(systemName: "minus.circle")
                    }
                    .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("Remove \(name)", bundle: .module))
            }
            retentionControls
            if case .removableVolume(_, let subfolder, let eject) = destination.kind {
                DriveSubfolderField(subfolder: subfolder) { newSubfolder in
                    onChange(CollectionOptions.settingSubfolder(newSubfolder, of: destination))
                }
                Toggle(
                    isOn: Binding(
                        get: { eject },
                        set: { onChange(CollectionEditing.settingEjectAfterRun($0, of: destination)) })
                ) {
                    Text("Eject the drive afterwards", bundle: .module)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
    }

    // MARK: Retention

    private enum RetentionChoice: Hashable {
        case last, latest, all
    }

    private var choice: Binding<RetentionChoice> {
        Binding(
            get: {
                switch destination.retention {
                case .keepLast: .last
                case .keepOnlyLatest: .latest
                case .keepAll: .all
                }
            },
            set: { newChoice in
                switch newChoice {
                case .last: setRetention(.keepLast(keptCount))
                case .latest: setRetention(.keepOnlyLatest)
                case .all: setRetention(.keepAll)
                }
            })
    }

    private var keptCount: Int {
        if case .keepLast(let count) = destination.retention { return count }
        return 5
    }

    private var retentionControls: some View {
        HStack(spacing: Spacing.small) {
            Picker(selection: choice) {
                Text("Keep the last …", bundle: .module).tag(RetentionChoice.last)
                Text("Keep only the latest", bundle: .module).tag(RetentionChoice.latest)
                Text("Keep all", bundle: .module).tag(RetentionChoice.all)
            } label: {
                Text("Old backups", bundle: .module)
            }
            .fixedSize()
            if case .keepLast(let count) = destination.retention {
                Stepper(value: Binding(get: { count }, set: { setRetention(.keepLast($0)) }), in: 1...99) {
                    Text(count, format: .number)
                        .monospacedDigit()
                }
                .accessibilityLabel(Text("Number of backups to keep", bundle: .module))
                .accessibilityValue(Text(count, format: .number))
            }
        }
    }

    private func setRetention(_ retention: Retention) {
        var changed = destination
        changed.retention = retention
        onChange(changed)
    }
}

#Preview {
    Form {
        ForEach(SampleCollections.all.flatMap(\.destinations)) { destination in
            DestinationRow(
                destination: destination, name: FrameText.destinationName(destination, home: .homeDirectory),
                onChange: { _ in }, onRemove: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: 380)
}
