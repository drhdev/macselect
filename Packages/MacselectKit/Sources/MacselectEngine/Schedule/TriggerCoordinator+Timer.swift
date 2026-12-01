import Foundation
import MacselectModel
import MacselectPorts

// MARK: - Single timer and catch-up

extension TriggerCoordinator {
    /// Waits for the earliest due date of all schedules and share deadlines with exactly one task.
    ///
    /// Re-arming with an unchanged due date keeps the running wait unless `force` is set, e.g. after wake
    /// or a clock change, when the remaining interval has to be measured again.
    func armTimer(force: Bool = false) {
        guard isStarted else {
            cancelTimer()
            return
        }
        let now = clock.now
        let items = dueItems(after: now)
        pendingItems = items
        guard let due = items.map(\.date).min() else {
            cancelTimer()
            return
        }
        if !force, due == timerDue, timerTask != nil { return }
        timerTask?.cancel()
        timerGeneration += 1
        let generation = timerGeneration
        timerDue = due
        timerArmedAt = now
        let interval = max(0, due.timeIntervalSince(now))
        let tolerance = Duration.seconds(max(1, interval * 0.1))
        let clock = clock
        timerTask = Task(priority: .utility) { [weak self] in
            do {
                try await clock.sleep(until: due, tolerance: tolerance)
            } catch {
                return
            }
            await self?.timerFired(generation: generation)
        }
    }

    func cancelTimer() {
        timerTask?.cancel()
        timerTask = nil
        timerDue = nil
        timerArmedAt = nil
        pendingItems = []
    }

    /// Catches up the most recent missed occurrence of each schedule once, then re-arms the timer.
    func checkMissedSchedules() async {
        guard isStarted else { return }
        let now = clock.now
        for id in Array(plan.schedules.keys) {
            guard let reference = await catchUpReference(for: id) else { continue }
            guard isStarted, let schedules = plan.schedules[id] else { continue }
            let missed = schedules.compactMap {
                calculator.missedOccurrence(of: $0, lastRun: reference, now: now, calendar: clock.calendar)
            }.max()
            guard let missed else { continue }
            handledOccurrence[id] = max(handledOccurrence[id] ?? missed, missed)
            await startRun(id, trigger: .catchUp)
        }
        armTimer(force: true)
    }

    // MARK: Private

    private func dueItems(after now: Date) -> [DueItem] {
        var items: [DueItem] = []
        for (id, schedules) in plan.schedules {
            for schedule in schedules {
                guard let date = calculator.nextOccurrence(of: schedule, after: now, calendar: clock.calendar)
                else { continue }
                items.append(DueItem(collectionID: id, date: date, kind: .schedule(schedule)))
            }
        }
        for id in plan.shareMaxAgeDays.keys where isShareReachable(id) {
            guard let deadline = shareDeadline(for: id) else { continue }
            items.append(DueItem(collectionID: id, date: deadline, kind: .shareAge))
        }
        return items
    }

    private func timerFired(generation: Int) async {
        guard isStarted, generation == timerGeneration else { return }
        let armedAt = timerArmedAt ?? clock.now
        let due = pendingItems.filter { $0.date <= clock.now }
        timerTask = nil
        timerDue = nil
        for item in due {
            switch item.kind {
            case .schedule(let schedule):
                await fireSchedule(schedule, of: item.collectionID, occurrence: item.date, armedAt: armedAt)
            case .shareAge:
                await checkShare(item.collectionID)
            }
        }
        armTimer()
    }

    private func fireSchedule(_ schedule: Schedule, of id: CollectionID, occurrence: Date, armedAt: Date) async {
        if let handled = handledOccurrence[id], handled >= occurrence { return }
        handledOccurrence[id] = occurrence
        let waited = max(0, occurrence.timeIntervalSince(armedAt))
        let grace = max(timing.lateness.timeInterval, waited * 0.1)
        let isLate = clock.now.timeIntervalSince(occurrence) > grace
        if !isLate {
            await startRun(id, trigger: .schedule)
        } else if schedule.catchUp {
            await startRun(id, trigger: .catchUp)
        } else {
            logger.info("Missed occurrence of \(id, privacy: .public) skipped, catch-up is off")
        }
    }

    /// The point after which an occurrence counts as missed: the latest of the newest history record and the
    /// last handled occurrence, or the time the schedule became known if neither exists. `nil` on a read error.
    private func catchUpReference(for id: CollectionID) async -> Date? {
        let newestRecord: Date?
        do {
            newestRecord = try await history.records(for: id, limit: 1).first?.startedAt
        } catch {
            logger.error("History unreadable for \(id, privacy: .public), no catch-up: \(error, privacy: .private)")
            return nil
        }
        let candidates = [newestRecord, handledOccurrence[id]].compactMap(\.self)
        return candidates.max() ?? scheduleKnownSince[id]
    }
}
