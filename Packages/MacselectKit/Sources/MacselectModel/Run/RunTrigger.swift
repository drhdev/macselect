/// What started a run; recorded in the history.
public enum RunTrigger: String, Hashable, Sendable, Codable {
    case manual
    case menuBar
    case schedule
    case catchUp
    case volumeMount
    case shareReachable
    case atLogin
    case commandLine
    case shortcut
}
