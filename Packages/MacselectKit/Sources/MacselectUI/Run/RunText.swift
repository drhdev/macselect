import Foundation
import MacselectModel

/// Everyday-language texts for runs (concept §6.3: "Collecting files… · Encrypting… · Verifying…").
enum RunText {
    /// Phase name; `destinationName` is used while copying to a destination.
    static func phase(_ phase: RunPhase, destinationName: String? = nil) -> LocalizedStringResource {
        switch phase {
        case .resolving: LocalizedStringResource("Collecting files…", bundle: .macselectUI)
        case .preflight: LocalizedStringResource("Checking destinations…", bundle: .macselectUI)
        case .creatingImage: LocalizedStringResource("Creating encrypted image…", bundle: .macselectUI)
        case .mounting: LocalizedStringResource("Opening image…", bundle: .macselectUI)
        case .copying: LocalizedStringResource("Copying files…", bundle: .macselectUI)
        case .synchronizing: LocalizedStringResource("Updating backup…", bundle: .macselectUI)
        case .writingManifest: LocalizedStringResource("Writing table of contents…", bundle: .macselectUI)
        case .unmounting: LocalizedStringResource("Closing image…", bundle: .macselectUI)
        case .converting: LocalizedStringResource("Encrypting…", bundle: .macselectUI)
        case .verifying: LocalizedStringResource("Verifying…", bundle: .macselectUI)
        case .transferring:
            if let destinationName {
                LocalizedStringResource("Copying to \(destinationName)…", bundle: .macselectUI)
            } else {
                LocalizedStringResource("Copying to destination…", bundle: .macselectUI)
            }
        case .applyingRetention: LocalizedStringResource("Removing old backups…", bundle: .macselectUI)
        case .cleaningUp: LocalizedStringResource("Cleaning up…", bundle: .macselectUI)
        case .finished: LocalizedStringResource("Finished", bundle: .macselectUI)
        }
    }

    /// What started a run, for the history.
    static func trigger(_ trigger: RunTrigger) -> LocalizedStringResource {
        switch trigger {
        case .manual: LocalizedStringResource("Manual", bundle: .macselectUI)
        case .menuBar: LocalizedStringResource("Menu bar", bundle: .macselectUI)
        case .schedule: LocalizedStringResource("Schedule", bundle: .macselectUI)
        case .catchUp: LocalizedStringResource("Caught up", bundle: .macselectUI)
        case .volumeMount: LocalizedStringResource("Drive connected", bundle: .macselectUI)
        case .shareReachable: LocalizedStringResource("NAS reachable", bundle: .macselectUI)
        case .atLogin: LocalizedStringResource("At login", bundle: .macselectUI)
        case .commandLine: LocalizedStringResource("Command line", bundle: .macselectUI)
        case .shortcut: LocalizedStringResource("Shortcuts", bundle: .macselectUI)
        }
    }

    /// Remaining time such as "2 min, 5 sec"; `nil` when unknown.
    static func remaining(_ duration: Duration?) -> String? {
        guard let duration, duration > .zero else { return nil }
        // Rounded up to five seconds, so the display does not flicker every second.
        let seconds = duration.components.seconds + (duration.components.attoseconds > 0 ? 1 : 0)
        let rounded = Duration.seconds(max(5, ((seconds + 4) / 5) * 5))
        return rounded.formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    /// Duration of a finished run such as "1 min, 12 sec".
    static func duration(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }
}
