import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("TriggerCoordinator")
struct TriggerCoordinatorTests {
    let evening = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))
    let morning = Schedule(frequency: .daily, time: TimeOfDay(hour: 8, minute: 0))

    // MARK: Resource rules

    @Test func manualCollectionsObserveNothing() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        await harness.coordinator.start(with: [BackupCollection(name: "Manual")])
        await harness.settle()
        #expect(harness.volumes.source.subscriberCount == 0)
        #expect(harness.reachability.source.subscriberCount == 0)
        #expect(harness.events.source.subscriberCount == 0)
        #expect(harness.clock.pendingSleepers == 0)
        #expect(await harness.coordinator.nextDueDate == nil)
        #expect(harness.triggers.isEmpty)
    }

    @Test func onlyOneTimerForTheEarliestSchedule() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        let first = BackupCollection(name: "Evening", triggers: [.schedule(evening)])
        let second = BackupCollection(name: "Morning", triggers: [.schedule(morning)])
        await harness.coordinator.start(with: [first, second])

        #expect(await harness.coordinator.nextDueDate == (try gmt(2027, 5, 10, 20)))
        #expect(await harness.timerIsPending())
        await harness.coordinator.collectionsDidChange([first, second])
        await harness.settle()
        #expect(harness.clock.pendingSleepers == 1)

        harness.clock.set(try gmt(2027, 5, 10, 20))
        #expect(await harness.eventually { harness.triggers(of: first) == [.schedule] })
        #expect(harness.triggers(of: second).isEmpty)
        #expect(await harness.coordinator.nextDueDate == (try gmt(2027, 5, 11, 8)))
        #expect(await harness.timerIsPending())
    }

    @Test func stopEndsAllObservation() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        var collection = try shareCollection()
        collection.triggers += [.schedule(evening), .volumeMount(volumeUUID: "A1"), .atLogin]
        await harness.coordinator.start(with: [collection])
        #expect(harness.volumes.source.subscriberCount == 1)
        #expect(harness.reachability.source.subscriberCount == 1)
        #expect(harness.events.source.subscriberCount == 1)
        #expect(await harness.timerIsPending())

        await harness.coordinator.stop()
        #expect(
            await harness.eventually {
                harness.volumes.source.subscriberCount == 0 && harness.reachability.source.subscriberCount == 0
                    && harness.events.source.subscriberCount == 0 && harness.clock.pendingSleepers == 0
            })
        #expect(await harness.coordinator.nextDueDate == nil)
    }

    // MARK: Schedule and catch-up

    @Test func lateTimerCountsAsCatchUp() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        let collection = BackupCollection(name: "Evening", triggers: [.schedule(evening)])
        await harness.coordinator.start(with: [collection])
        #expect(await harness.timerIsPending())

        // The Mac slept through 20:00 and wakes the next morning.
        harness.clock.set(try gmt(2027, 5, 11, 9))
        #expect(await harness.eventually { harness.triggers == [.catchUp] })
        harness.events.source.send(.didWake)
        await harness.settle()
        #expect(harness.triggers == [.catchUp])
        #expect(await harness.coordinator.nextDueDate == (try gmt(2027, 5, 11, 20)))
    }

    @Test func lateTimerWithoutCatchUpIsSkipped() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        let noCatchUp = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0), catchUp: false)
        await harness.coordinator.start(with: [BackupCollection(name: "Evening", triggers: [.schedule(noCatchUp)])])
        #expect(await harness.timerIsPending())

        harness.clock.set(try gmt(2027, 5, 11, 9))
        #expect(await harness.eventually { await harness.coordinator.nextDueDate == (try? gmt(2027, 5, 11, 20)) })
        await harness.settle()
        #expect(harness.triggers.isEmpty)
    }

    @Test func missedRunIsCaughtUpAtStartOnce() async throws {
        let collection = BackupCollection(name: "Evening", triggers: [.schedule(evening)])
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), records: [successfulRecord(of: collection, at: try gmt(2027, 5, 8, 20))])
        await harness.coordinator.start(with: [collection])
        #expect(await harness.eventually { harness.triggers == [.catchUp] })

        harness.events.source.send(.didWake)
        harness.events.source.send(.sessionDidBecomeActive)
        harness.events.source.send(.clockChanged)
        await harness.settle()
        #expect(harness.triggers == [.catchUp])
        #expect(await harness.timerIsPending())
    }

    @Test func noCatchUpAfterARecentRunOrWithoutHistory() async throws {
        let recent = BackupCollection(name: "Recent", triggers: [.schedule(evening)])
        let fresh = BackupCollection(name: "Fresh", triggers: [.schedule(evening)])
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), records: [successfulRecord(of: recent, at: try gmt(2027, 5, 9, 20, 1))])
        await harness.coordinator.start(with: [recent, fresh])
        harness.events.source.send(.didWake)
        await harness.settle()
        #expect(harness.triggers.isEmpty)
    }

    @Test func wakeDoesNotRepeatATimerRun() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        await harness.coordinator.start(with: [BackupCollection(name: "Evening", triggers: [.schedule(evening)])])
        #expect(await harness.timerIsPending())
        harness.clock.set(try gmt(2027, 5, 10, 20))
        #expect(await harness.eventually { harness.triggers == [.schedule] })

        harness.events.source.send(.didWake)
        await harness.settle()
        #expect(harness.triggers == [.schedule])
        #expect(harness.clock.pendingSleepers == 1)
    }

    // MARK: Volume

    @Test func volumeMountStartsMatchingCollectionWithDebounce() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        let collection = BackupCollection(name: "Stick", triggers: [.volumeMount(volumeUUID: "abc-1")])
        await harness.coordinator.start(with: [collection])
        #expect(harness.volumes.source.subscriberCount == 1)
        #expect(harness.events.source.subscriberCount == 0)

        harness.volumes.source.send(.mounted(volume(uuid: "OTHER")))
        harness.volumes.source.send(.mounted(volume(uuid: nil)))
        harness.volumes.source.send(.unmounted(mountPoint: URL(filePath: "/Volumes/X"), uuid: "ABC-1"))
        harness.volumes.source.send(.mounted(volume(uuid: "ABC-1")))
        harness.volumes.source.send(.mounted(volume(uuid: "ABC-1")))
        #expect(await harness.eventually { harness.triggers == [.volumeMount] })
        await harness.settle()
        #expect(harness.triggers == [.volumeMount])

        harness.clock.advance(by: 61)
        harness.volumes.source.send(.mounted(volume(uuid: "abc-1")))
        #expect(await harness.eventually { harness.triggers == [.volumeMount, .volumeMount] })

        await harness.coordinator.collectionsDidChange([BackupCollection(id: collection.id, name: "Stick")])
        #expect(await harness.eventually { harness.volumes.source.subscriberCount == 0 })
    }

    @Test func runningCollectionIsNotStartedAgain() async throws {
        let runner = StubRunExecutor(phases: [.copying], stepDelay: .seconds(30))
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), runner: runner, timing: .init(cooldown: .zero))
        let collection = BackupCollection(name: "Stick", triggers: [.volumeMount(volumeUUID: "A1")])
        await harness.coordinator.start(with: [collection])

        harness.volumes.source.send(.mounted(volume(uuid: "A1")))
        #expect(await harness.eventually { harness.triggers.count == 1 })
        #expect(await harness.eventually { await runner.isRunning(collection.id) })
        harness.volumes.source.send(.mounted(volume(uuid: "A1")))
        await harness.settle()
        #expect(harness.triggers.count == 1)
        await runner.cancel(collection.id)
        await harness.coordinator.stop()
    }

    // MARK: Share reachable

    @Test func reachableShareRunsWhenTheLastSuccessIsTooOld() async throws {
        let collection = try shareCollection(maxAgeDays: 7)
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), records: [successfulRecord(of: collection, at: try gmt(2027, 5, 1, 12))])
        await harness.coordinator.start(with: [collection])
        #expect(harness.reachability.source.subscriberCount == 1)
        #expect(harness.events.source.subscriberCount == 0)
        #expect(await harness.coordinator.nextDueDate == nil)

        harness.reachability.source.send(true)
        #expect(await harness.eventually { harness.triggers == [.shareReachable] })
    }

    @Test func reachableShareWaitsForTheDeadlineWithTheSingleTimer() async throws {
        let collection = try shareCollection(maxAgeDays: 7)
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), records: [successfulRecord(of: collection, at: try gmt(2027, 5, 8, 12))])
        await harness.coordinator.start(with: [collection])

        harness.reachability.source.send(true)
        #expect(await harness.eventually { await harness.coordinator.nextDueDate == (try? gmt(2027, 5, 15, 12)) })
        #expect(await harness.timerIsPending())
        #expect(harness.triggers.isEmpty)

        harness.clock.set(try gmt(2027, 5, 15, 12))
        #expect(await harness.eventually { harness.triggers == [.shareReachable] })
    }

    @Test func unreachableShareCancelsTheDeadline() async throws {
        let collection = try shareCollection(maxAgeDays: 7)
        let harness = CoordinatorHarness(
            now: try gmt(2027, 5, 10, 12), records: [successfulRecord(of: collection, at: try gmt(2027, 5, 8, 12))])
        await harness.coordinator.start(with: [collection])
        harness.reachability.source.send(true)
        #expect(await harness.timerIsPending())

        harness.reachability.source.send(false)
        #expect(await harness.eventually { harness.clock.pendingSleepers == 0 })
        #expect(await harness.coordinator.nextDueDate == nil)
    }

    @Test func flappingShareDoesNotRetryBeforeTheRetryInterval() async throws {
        let collection = try shareCollection(maxAgeDays: 7)
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12), timing: .init(cooldown: .zero))
        await harness.coordinator.start(with: [collection])

        // No successful run in the history: the first reachability starts a run, which does not succeed.
        harness.reachability.source.send(true)
        #expect(await harness.eventually { harness.triggers == [.shareReachable] })
        harness.reachability.source.send(false)
        harness.reachability.source.send(true)
        harness.reachability.source.send(true)
        await harness.settle()
        #expect(harness.triggers == [.shareReachable])
        #expect(await harness.coordinator.nextDueDate == (try gmt(2027, 5, 10, 13)))

        harness.clock.set(try gmt(2027, 5, 10, 13))
        #expect(await harness.eventually { harness.triggers == [.shareReachable, .shareReachable] })
    }

    // MARK: At login

    @Test func loginTriggerRunsAtStartAndOnSessionActivation() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        let collection = BackupCollection(name: "Login", triggers: [.atLogin])
        await harness.coordinator.start(with: [collection])
        #expect(harness.triggers == [.atLogin])
        #expect(harness.events.source.subscriberCount == 1)

        harness.events.source.send(.sessionDidBecomeActive)
        await harness.settle()
        #expect(harness.triggers == [.atLogin])

        harness.clock.advance(by: 120)
        harness.events.source.send(.sessionDidBecomeActive)
        harness.events.source.send(.didWake)
        #expect(await harness.eventually { harness.triggers == [.atLogin, .atLogin] })
        await harness.settle()
        #expect(harness.triggers == [.atLogin, .atLogin])
    }

    @Test func runRequestCarriesTheCurrentCollectionWithoutPassword() async throws {
        let harness = CoordinatorHarness(now: try gmt(2027, 5, 10, 12))
        var collection = BackupCollection(name: "Old", triggers: [.volumeMount(volumeUUID: "A1")])
        await harness.coordinator.start(with: [collection])
        collection.name = "Renamed"
        await harness.coordinator.collectionsDidChange([collection])

        harness.volumes.source.send(.mounted(volume(uuid: "A1")))
        #expect(await harness.eventually { harness.runner.receivedRequests.count == 1 })
        let request = try #require(harness.runner.receivedRequests.first)
        #expect(request.collection.name == "Renamed")
        #expect(request.password == nil)
        #expect(!request.isUserInitiated)
    }
}
