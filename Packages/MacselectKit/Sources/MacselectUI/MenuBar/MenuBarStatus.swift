import Foundation
import MacselectModel

/// Status of one collection as the menu bar shows it: running, last result or never backed up.
enum MenuBarStatus: Hashable {
    case running(fraction: Double)
    case finished(RunOutcome, at: Date)
    case neverBackedUp

    init(runState: RunState) {
        if runState.isRunning {
            self = .running(fraction: runState.progress?.fractionCompleted ?? 0)
        } else if let record = runState.lastRecord {
            self = .finished(record.outcome, at: record.finishedAt)
        } else {
            self = .neverBackedUp
        }
    }

    var level: StatusLevel {
        switch self {
        case .running: .running
        case .finished(let outcome, _): outcome.level
        case .neverBackedUp: .info
        }
    }

    /// Short everyday text, e.g. "Succeeded · yesterday" or "Backing up… 42 %".
    var text: String {
        switch self {
        case .running(let fraction):
            String(
                localized: LocalizedStringResource(
                    "Backing up… \(fraction.formatted(.percent.precision(.fractionLength(0))))",
                    bundle: .macselectUI))
        case .finished(let outcome, let date):
            String(
                localized: LocalizedStringResource(
                    "\(String(localized: outcome.label)) · \(date.formatted(.relative(presentation: .named)))",
                    bundle: .macselectUI))
        case .neverBackedUp:
            String(localized: LocalizedStringResource("Not backed up yet", bundle: .macselectUI))
        }
    }

    /// The most urgent level over all collections: running beats error beats warning beats OK.
    /// - Returns: `nil` when there is nothing to report (no collections or none backed up yet).
    static func overallLevel(of statuses: [MenuBarStatus]) -> StatusLevel? {
        let levels = statuses.map(\.level)
        for candidate in [StatusLevel.running, .error, .warning, .ok] where levels.contains(candidate) {
            return candidate
        }
        return nil
    }

    /// Template symbol of the menu bar icon for an overall level. Static, never animated.
    static func symbolName(for level: StatusLevel?) -> String {
        switch level {
        case .running: "arrow.triangle.2.circlepath.circle"
        case .error: "exclamationmark.octagon"
        case .warning: "exclamationmark.triangle"
        case .ok, .info, nil: "archivebox"
        }
    }
}
