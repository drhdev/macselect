/// A recurring time (concept §4.6). Missed runs can be caught up after wake or launch.
public struct Schedule: Hashable, Sendable {
    public enum Frequency: Hashable, Sendable {
        case daily
        /// Weekday as in `Calendar`: 1 = Sunday … 7 = Saturday.
        case weekly(weekday: Int)
        /// Day of month 1…31; months that are shorter use their last day.
        case monthly(day: Int)
    }

    public var frequency: Frequency
    public var time: TimeOfDay
    public var catchUp: Bool

    public init(frequency: Frequency, time: TimeOfDay, catchUp: Bool = true) {
        self.frequency = frequency
        self.time = time
        self.catchUp = catchUp
    }
}
