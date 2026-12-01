import MacselectModel

/// The triggers of a collection as editable fields for the "When" popover. Converts to and from the stored
/// `[Trigger]` list; the manual trigger is always present (concept §4.6).
struct TriggerSettings: Hashable, Sendable {
    var schedule: Schedule?
    /// Volume UUIDs of drives whose connection starts a run, in stored order without duplicates.
    var volumeUUIDs: [String]
    /// "At least every X days, as soon as the NAS is there"; `nil` when the trigger is off.
    var shareReachableMaxAgeDays: Int?
    var atLogin: Bool

    /// Default interval offered when the share trigger is switched on.
    static let defaultShareMaxAgeDays = 7
    /// Default time offered when a schedule is switched on.
    static let defaultSchedule = Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0))

    init(
        schedule: Schedule? = nil, volumeUUIDs: [String] = [], shareReachableMaxAgeDays: Int? = nil,
        atLogin: Bool = false
    ) {
        self.schedule = schedule
        self.volumeUUIDs = volumeUUIDs
        self.shareReachableMaxAgeDays = shareReachableMaxAgeDays
        self.atLogin = atLogin
    }

    /// Reads the fields from a stored trigger list. Only the first schedule and share trigger are used.
    init(_ triggers: [Trigger]) {
        self.init()
        for trigger in triggers {
            switch trigger {
            case .manual:
                break
            case .schedule(let value):
                if schedule == nil { schedule = value }
            case .volumeMount(let uuid):
                if !volumeUUIDs.contains(uuid) { volumeUUIDs.append(uuid) }
            case .shareReachable(let days):
                if shareReachableMaxAgeDays == nil { shareReachableMaxAgeDays = days }
            case .atLogin:
                atLogin = true
            }
        }
    }

    /// The stored form, in a fixed order: manual, schedule, drives, share, login.
    var triggers: [Trigger] {
        var result: [Trigger] = [.manual]
        if let schedule { result.append(.schedule(schedule)) }
        result += volumeUUIDs.map { .volumeMount(volumeUUID: $0) }
        if let shareReachableMaxAgeDays { result.append(.shareReachable(maxAgeDays: max(1, shareReachableMaxAgeDays))) }
        if atLogin { result.append(.atLogin) }
        return result
    }

    /// Whether anything besides the manual trigger is set.
    var isAutomatic: Bool {
        schedule != nil || !volumeUUIDs.isEmpty || shareReachableMaxAgeDays != nil || atLogin
    }

    /// Switches the drive trigger for one volume on or off.
    mutating func setVolumeTrigger(_ uuid: String, enabled: Bool) {
        if enabled {
            if !volumeUUIDs.contains(uuid) { volumeUUIDs.append(uuid) }
        } else {
            volumeUUIDs.removeAll { $0 == uuid }
        }
    }

    /// Drops drive triggers whose volume is no longer a destination of the collection.
    mutating func removeVolumeTriggers(notIn destinations: [Destination]) {
        let uuids = Set(destinations.compactMap(\.volumeUUID))
        volumeUUIDs.removeAll { !uuids.contains($0) }
    }
}

extension Destination {
    /// Volume UUID of a removable drive destination.
    var volumeUUID: String? {
        guard case .removableVolume(let uuid, _, _) = kind else { return nil }
        return uuid
    }

    /// Whether the destination is a network share.
    var isNetworkShare: Bool {
        guard case .networkShare = kind else { return false }
        return true
    }
}
