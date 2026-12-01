import MacselectModel
import Testing

@testable import MacselectUI

@Suite("TriggerSettings")
struct TriggerSettingsTests {
    private let schedule = Schedule(frequency: .weekly(weekday: 1), time: TimeOfDay(hour: 20, minute: 0))

    @Test func roundTripKeepsAllTriggersInFixedOrder() {
        let stored: [Trigger] = [
            .atLogin, .volumeMount(volumeUUID: "A"), .schedule(schedule), .shareReachable(maxAgeDays: 3), .manual,
        ]
        let settings = TriggerSettings(stored)
        #expect(settings.schedule == schedule)
        #expect(settings.volumeUUIDs == ["A"])
        #expect(settings.shareReachableMaxAgeDays == 3)
        #expect(settings.atLogin)
        #expect(
            settings.triggers == [
                .manual, .schedule(schedule), .volumeMount(volumeUUID: "A"), .shareReachable(maxAgeDays: 3), .atLogin,
            ])
    }

    @Test func manualTriggerIsAlwaysPresent() {
        let settings = TriggerSettings([])
        #expect(settings.triggers == [.manual])
        #expect(!settings.isAutomatic)
    }

    @Test func duplicateVolumesAndSecondScheduleAreDropped() {
        let other = Schedule(frequency: .daily, time: TimeOfDay(hour: 8, minute: 0))
        let settings = TriggerSettings([
            .volumeMount(volumeUUID: "A"), .volumeMount(volumeUUID: "A"), .schedule(schedule), .schedule(other),
        ])
        #expect(settings.volumeUUIDs == ["A"])
        #expect(settings.schedule == schedule)
    }

    @Test func volumeTriggerCanBeSwitchedOnAndOff() {
        var settings = TriggerSettings()
        settings.setVolumeTrigger("A", enabled: true)
        settings.setVolumeTrigger("A", enabled: true)
        settings.setVolumeTrigger("B", enabled: true)
        #expect(settings.volumeUUIDs == ["A", "B"])
        settings.setVolumeTrigger("A", enabled: false)
        #expect(settings.volumeUUIDs == ["B"])
        #expect(settings.isAutomatic)
    }

    @Test func volumeTriggersOfRemovedDrivesAreDropped() {
        var settings = TriggerSettings(volumeUUIDs: ["A", "B"])
        let remaining = [
            Destination(kind: .removableVolume(volumeUUID: "B", subfolder: "", ejectAfterRun: false)),
            Destination(kind: .localFolder(SourceRef(path: "~/Backups"))),
        ]
        settings.removeVolumeTriggers(notIn: remaining)
        #expect(settings.volumeUUIDs == ["B"])
    }

    @Test func shareIntervalIsAtLeastOneDay() {
        let settings = TriggerSettings(shareReachableMaxAgeDays: 0)
        #expect(settings.triggers.contains(.shareReachable(maxAgeDays: 1)))
    }
}
