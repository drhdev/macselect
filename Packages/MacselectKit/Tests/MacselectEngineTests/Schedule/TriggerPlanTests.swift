import Foundation
import MacselectModel
import Testing

@testable import MacselectEngine

@Suite("TriggerPlan")
struct TriggerPlanTests {
    @Test func manualOnlyNeedsNoObservation() {
        let plan = TriggerPlan(collections: [BackupCollection(name: "Manual")])
        #expect(plan.schedules.isEmpty)
        #expect(plan.volumeTriggers.isEmpty)
        #expect(plan.shareHosts.isEmpty)
        #expect(!plan.needsSystemEvents)
    }

    @Test func groupsTriggersByWhatIsObserved() throws {
        let schedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
        let nas = try #require(URL(string: "smb://NAS.local/backup"))
        let first = BackupCollection(
            name: "First",
            destinations: [Destination(kind: .networkShare(url: nas, username: nil))],
            triggers: [
                .schedule(schedule), .volumeMount(volumeUUID: " a1b2 "), .shareReachable(maxAgeDays: 7),
                .shareReachable(maxAgeDays: 3), .atLogin, .atLogin,
            ])
        let second = BackupCollection(name: "Second", triggers: [.volumeMount(volumeUUID: "A1B2")])
        let plan = TriggerPlan(collections: [first, second])

        #expect(plan.schedules[first.id] == [schedule])
        #expect(plan.volumeTriggers == ["A1B2": [first.id, second.id]])
        #expect(plan.shareHosts == ["nas.local": [first.id]])
        #expect(plan.shareMaxAgeDays[first.id] == 3)
        #expect(plan.loginCollections == [first.id])
        #expect(plan.hosts(for: first.id) == ["nas.local"])
        #expect(plan.needsSystemEvents)
    }

    @Test func shareTriggerWithoutNetworkDestinationObservesNothing() {
        let collection = BackupCollection(
            name: "Local", destinations: [Destination(kind: .localFolder(SourceRef(path: "~/Backups")))],
            triggers: [.shareReachable(maxAgeDays: 7)])
        let plan = TriggerPlan(collections: [collection])
        #expect(plan.shareHosts.isEmpty)
        #expect(plan.shareMaxAgeDays.isEmpty)
    }

    @Test func negativeDaysCountAsZero() throws {
        let nas = try #require(URL(string: "nfs://nas.local/export"))
        let collection = BackupCollection(
            name: "Share", destinations: [Destination(kind: .networkShare(url: nas, username: nil))],
            triggers: [.shareReachable(maxAgeDays: -2)])
        #expect(TriggerPlan(collections: [collection]).shareMaxAgeDays[collection.id] == 0)
    }
}
