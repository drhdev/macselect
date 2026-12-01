import Foundation
import MacselectModel
import MacselectPorts

// MARK: - Observation of volumes, shares and system events

extension TriggerCoordinator {
    /// Consumes exactly the streams the current triggers need and ends all others.
    ///
    /// Streams are requested synchronously here, so observation starts before `start(with:)` returns.
    func reconcileObservations() {
        reconcileVolumeObservation()
        reconcileHostObservation()
        reconcileSystemEventObservation()
    }

    /// Whether any host of the collection's share destinations is currently reachable.
    func isShareReachable(_ id: CollectionID) -> Bool {
        plan.hosts(for: id).contains { reachableHosts.contains($0) }
    }

    /// When the share trigger is due next: the last success plus its days, but not before the retry interval
    /// after the last attempt. `nil` until the history has been read.
    func shareDeadline(for id: CollectionID) -> Date? {
        guard let days = plan.shareMaxAgeDays[id], loadedHistory.contains(id) else { return nil }
        var deadline = Date.distantPast
        if let success = lastSuccess[id], let due = clock.calendar.date(byAdding: .day, value: days, to: success) {
            deadline = due
        }
        if let attempt = lastShareAttempt[id] {
            deadline = max(deadline, attempt.addingTimeInterval(timing.shareRetryInterval.timeInterval))
        }
        return deadline
    }

    /// Starts a share-triggered run if a share is reachable and the deadline has passed.
    func checkShare(_ id: CollectionID) async {
        await refreshHistory(id)
        guard isStarted, isShareReachable(id), let deadline = shareDeadline(for: id), deadline <= clock.now
        else { return }
        // Recorded before starting so a debounced or failing attempt cannot fire again right away.
        lastShareAttempt[id] = clock.now
        await startRun(id, trigger: .shareReachable)
    }

    /// Reads the last successful run of a collection. On a read error a run counts as due.
    func refreshHistory(_ id: CollectionID) async {
        do {
            let record = try await history.lastSuccessfulRun(for: id)
            lastSuccess[id] = record?.startedAt
        } catch {
            logger.error("History unreadable for \(id, privacy: .public): \(error, privacy: .private)")
            lastSuccess[id] = nil
        }
        if plan.shareMaxAgeDays[id] != nil { loadedHistory.insert(id) }
    }

    // MARK: Private

    private func reconcileVolumeObservation() {
        if plan.volumeTriggers.isEmpty {
            volumeTask?.cancel()
            volumeTask = nil
        } else if volumeTask == nil {
            let stream = volumes.volumeEvents()
            volumeTask = Task(priority: .utility) { [weak self] in
                for await event in stream {
                    await self?.handleVolumeEvent(event)
                }
            }
        }
    }

    private func reconcileHostObservation() {
        let wanted = Set(plan.shareHosts.keys)
        for (host, task) in hostTasks where !wanted.contains(host) {
            task.cancel()
            hostTasks[host] = nil
            reachableHosts.remove(host)
        }
        for host in wanted where hostTasks[host] == nil {
            let stream = reachability.reachability(of: host)
            hostTasks[host] = Task(priority: .utility) { [weak self] in
                for await reachable in stream {
                    await self?.handleReachability(reachable, of: host)
                }
            }
        }
    }

    private func reconcileSystemEventObservation() {
        if !plan.needsSystemEvents {
            systemEventTask?.cancel()
            systemEventTask = nil
        } else if systemEventTask == nil {
            let stream = systemEvents.events()
            systemEventTask = Task(priority: .utility) { [weak self] in
                for await event in stream {
                    await self?.handleSystemEvent(event)
                }
            }
        }
    }

    private func handleVolumeEvent(_ event: VolumeEvent) async {
        guard isStarted, case .mounted(let volume) = event, let uuid = volume.uuid else { return }
        for id in plan.volumeTriggers[TriggerPlan.normalizedVolumeUUID(uuid)] ?? [] {
            await startRun(id, trigger: .volumeMount)
        }
    }

    private func handleReachability(_ reachable: Bool, of host: String) async {
        guard isStarted, hostTasks[host] != nil else { return }
        guard reachable else {
            if reachableHosts.remove(host) != nil { armTimer() }
            return
        }
        // Only the transition to reachable counts; repeated "reachable" values are ignored.
        guard reachableHosts.insert(host).inserted else { return }
        for id in plan.shareHosts[host] ?? [] {
            await checkShare(id)
        }
        armTimer()
    }

    private func handleSystemEvent(_ event: SystemEvent) async {
        guard isStarted else { return }
        switch event {
        case .didWake, .clockChanged:
            await checkMissedSchedules()
        case .sessionDidBecomeActive:
            await checkMissedSchedules()
            await runLoginTriggers()
        case .willSleep:
            break
        }
    }
}
