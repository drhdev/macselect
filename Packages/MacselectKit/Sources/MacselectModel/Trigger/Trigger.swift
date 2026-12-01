/// What starts a run automatically (concept §4.6).
public enum Trigger: Hashable, Sendable, Codable {
    case manual
    case schedule(Schedule)
    /// A specific drive was connected, identified by volume UUID.
    case volumeMount(volumeUUID: String)
    /// A network destination became reachable and the last successful run is older than `maxAgeDays`.
    case shareReachable(maxAgeDays: Int)
    case atLogin

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let type: String = try container.decode("type")
        switch type {
        case "manual":
            self = .manual
        case "schedule":
            let frequency: Schedule.Frequency
            if let weekday: Int = try container.decodeIfPresent("weekday") {
                frequency = .weekly(weekday: weekday)
            } else if let day: Int = try container.decodeIfPresent("day") {
                frequency = .monthly(day: day)
            } else {
                frequency = .daily
            }
            self = .schedule(
                Schedule(
                    frequency: frequency,
                    time: try container.decode("time"),
                    catchUp: try container.decodeIfPresent("catchUp") ?? true
                )
            )
        case "volumeMount":
            self = .volumeMount(volumeUUID: try container.decode("volumeUUID"))
        case "shareReachable":
            self = .shareReachable(maxAgeDays: try container.decodeIfPresent("maxAgeDays") ?? 7)
        case "atLogin":
            self = .atLogin
        default:
            throw DecodingError.dataCorruptedError(
                forKey: AnyCodingKey("type"), in: container, debugDescription: "Unknown trigger type \(type)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        switch self {
        case .manual:
            try container.encode("manual", for: "type")
        case .schedule(let schedule):
            try container.encode("schedule", for: "type")
            switch schedule.frequency {
            case .daily: break
            case .weekly(let weekday): try container.encode(weekday, for: "weekday")
            case .monthly(let day): try container.encode(day, for: "day")
            }
            try container.encode(schedule.time, for: "time")
            try container.encode(schedule.catchUp, for: "catchUp")
        case .volumeMount(let volumeUUID):
            try container.encode("volumeMount", for: "type")
            try container.encode(volumeUUID, for: "volumeUUID")
        case .shareReachable(let maxAgeDays):
            try container.encode("shareReachable", for: "type")
            try container.encode(maxAgeDays, for: "maxAgeDays")
        case .atLogin:
            try container.encode("atLogin", for: "type")
        }
    }
}
