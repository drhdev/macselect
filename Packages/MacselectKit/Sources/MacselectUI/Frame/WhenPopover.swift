import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The "When" popover: schedule, drive connection, NAS reachability and login (concept §4.6).
/// "Back Up Now" is always available, so the manual trigger is not shown as an option.
struct WhenPopover: View {
    let collection: BackupCollection
    let names: [DestinationID: String]
    /// The main window's undo manager, passed in by the window: the popover's own environment would give the
    /// popover window's manager, a separate stack from the editor's.
    let undoManager: UndoManager?

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services

    private var settings: TriggerSettings { TriggerSettings(collection.triggers) }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: scheduleEnabled) {
                    Text("On a schedule", bundle: .module)
                }
                if let schedule = settings.schedule {
                    ScheduleEditor(schedule: schedule, calendar: services.clock.calendar) { changed in
                        apply { $0.schedule = changed }
                    }
                    if let next = services.schedules.nextOccurrence(
                        of: schedule, after: services.clock.now, calendar: services.clock.calendar)
                    {
                        Text("Next backup: \(next.formatted(date: .complete, time: .shortened))", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Schedule", bundle: .module)
            }

            Section {
                let drives = collection.destinations.filter { $0.volumeUUID != nil }
                if drives.isEmpty {
                    Text("Add a drive as destination to back up when it is connected.", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(drives) { drive in
                    if let uuid = drive.volumeUUID {
                        Toggle(isOn: volumeEnabled(uuid)) {
                            Text("When “\(name(of: drive))” is connected", bundle: .module)
                        }
                    }
                }
                if collection.destinations.contains(where: \.isNetworkShare) {
                    Toggle(isOn: shareEnabled) {
                        Text("When the NAS is reachable", bundle: .module)
                    }
                    if let days = settings.shareReachableMaxAgeDays {
                        Stepper(
                            value: Binding(
                                get: { days }, set: { value in apply { $0.shareReachableMaxAgeDays = value } }),
                            in: 1...90
                        ) {
                            Text("If the last backup is older than \(days) days", bundle: .module)
                        }
                    }
                }
                Toggle(isOn: Binding(get: { settings.atLogin }, set: { value in apply { $0.atLogin = value } })) {
                    Text("At login", bundle: .module)
                }
            } header: {
                Text("Automatically", bundle: .module)
            } footer: {
                Text("You can always back up with “Back Up Now”.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .frame(minHeight: 260, maxHeight: 560)
    }

    // MARK: Bindings

    private var scheduleEnabled: Binding<Bool> {
        Binding(
            get: { settings.schedule != nil },
            set: { enabled in apply { $0.schedule = enabled ? TriggerSettings.defaultSchedule : nil } })
    }

    private var shareEnabled: Binding<Bool> {
        Binding(
            get: { settings.shareReachableMaxAgeDays != nil },
            set: { enabled in
                apply { $0.shareReachableMaxAgeDays = enabled ? TriggerSettings.defaultShareMaxAgeDays : nil }
            })
    }

    private func volumeEnabled(_ uuid: String) -> Binding<Bool> {
        Binding(
            get: { settings.volumeUUIDs.contains(uuid) },
            set: { enabled in apply { $0.setVolumeTrigger(uuid, enabled: enabled) } })
    }

    private func name(of destination: Destination) -> String {
        names[destination.id] ?? FrameText.destinationName(destination, home: services.paths.userHome)
    }

    private func apply(_ change: (inout TriggerSettings) -> Void) {
        var changed = settings
        change(&changed)
        appModel.updateCollection(
            collection.id, \.triggers, to: changed.triggers,
            actionName: LocalizedStringResource("Change Schedule", bundle: .macselectUI), undoManager: undoManager,
            editor: editor)
    }
}

#Preview {
    WhenPopover(collection: SampleCollections.enpass, names: [:], undoManager: nil)
        .environment(AppModel.preview)
        .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
}
