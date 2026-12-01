import Foundation
import MacselectModel

/// Writes reports as readable text. Sizes and dates go through `FormatStyle` (CLAUDE.md 3b).
///
/// The tool's own texts are English: the binary has no string catalog of its own, and scripts parse
/// `--json` instead of the text. Error messages of `MacselectError` are localized when possible.
nonisolated struct CLITextRenderer: Sendable {
    var locale: Locale
    var timeZone: TimeZone

    init(locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) {
        self.locale = locale
        self.timeZone = timeZone
    }

    // MARK: Commands

    func listing(_ listing: CLIReport.Listing) -> String {
        var lines: [String] = []
        if listing.collections.isEmpty {
            lines.append("No collections yet. Create one in macselect.")
        }
        for collection in listing.collections {
            lines.append(collection.name)
            var details = ["ID \(collection.id)", destinations(collection.destinationCount)]
            if collection.asksForPasswordEachRun { details.append("asks for the password on every backup") }
            lines.append("  " + details.joined(separator: " · "))
            if let run = collection.lastRun {
                lines.append("  Last backup: \(outcomeText(run.outcome)), \(date(run.finishedAt))")
            } else {
                lines.append("  Not backed up yet")
            }
        }
        for problem in listing.problems {
            lines.append("Warning: \(problem.message)")
            if let hint = problem.hint { lines.append("  \(hint)") }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    func preview(_ preview: CLIReport.Preview) -> String {
        var lines = ["\(preview.collection.name): \(files(preview.fileCount)), \(bytes(preview.totalBytes))"]
        for entry in preview.entries {
            let marker = entry.isIncluded ? (entry.status == "ok" ? "  " : "! ") : "✗ "
            var line = marker + entry.targetPath + (entry.isDirectory ? "/" : "")
            if !entry.isDirectory { line += "  " + bytes(entry.size) }
            if entry.status != "ok" { line += "  [" + statusText(entry.status, staleDays: entry.staleDays) + "]" }
            line += "  ← " + entry.sourcePath
            lines.append(line)
        }
        for issue in preview.issues {
            lines.append("! \(issue.path): \(statusText(issue.status, staleDays: issue.staleDays))")
        }
        for conflict in preview.conflicts {
            lines.append("! \(conflict.targetPath) is used twice; suggested name: \(conflict.suggestedName)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    func run(_ run: CLIReport.Run) -> String {
        var lines = ["\(run.collection.name): \(outcomeText(run.outcome))"]
        if let fileCount = run.fileCount, let totalBytes = run.totalBytes {
            lines.append("  \(files(fileCount)), \(bytes(totalBytes))")
        }
        for destination in run.destinations {
            switch destination.outcome {
            case "written":
                let size = destination.bytes.map { ", " + bytes($0) } ?? ""
                lines.append("  Written: \(destination.fileName ?? destination.destinationID)\(size)")
            case "skipped":
                lines.append("  Skipped a destination")
            default:
                lines.append("  A destination failed: \(destination.error?.message ?? "")")
                if let hint = destination.error?.hint { lines.append("    \(hint)") }
            }
        }
        if let error = run.error {
            lines.append(error.message)
            if let hint = error.hint { lines.append(hint) }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// An error for standard error.
    func problem(_ problem: CLIReport.Problem) -> String {
        var text = "Error: \(problem.message)\n"
        if let hint = problem.hint { text += "\(hint)\n" }
        return text
    }

    /// One progress line for standard error, e.g. "Encrypting… 40 %".
    func progress(phase: RunPhase, fraction: Double?) -> String {
        var line = phaseText(phase)
        if let fraction, fraction > 0, fraction < 1 {
            line += " " + fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))
        }
        return line + "\n"
    }

    // MARK: Words

    func phaseText(_ phase: RunPhase) -> String {
        switch phase {
        case .resolving: "Collecting files…"
        case .preflight: "Checking destinations…"
        case .creatingImage: "Creating the image…"
        case .mounting: "Opening the image…"
        case .copying: "Encrypting…"
        case .synchronizing: "Updating the image…"
        case .writingManifest: "Writing the table of contents…"
        case .unmounting: "Closing the image…"
        case .converting: "Compressing…"
        case .verifying: "Verifying…"
        case .transferring: "Copying to the destination…"
        case .applyingRetention: "Removing old backups…"
        case .cleaningUp: "Cleaning up…"
        case .finished: "Finished."
        }
    }

    func outcomeText(_ outcome: String) -> String {
        switch outcome {
        case "succeeded": "backed up"
        case "succeededWithWarnings": "backed up with warnings"
        case "cancelled": "cancelled"
        default: "failed"
        }
    }

    func statusText(_ status: String, staleDays: Int?) -> String {
        switch status {
        case "missing": "missing"
        case "noMatches": "no matching files"
        case "noAccess": "no access"
        case "needsFullDiskAccess": "needs Full Disk Access"
        case "needsRoot": "copied by the helper"
        case "systemProtected": "protected by the system"
        case "stale": staleDays.map { "outdated, \($0) days old" } ?? "outdated"
        case "moved": "moved"
        default: status
        }
    }

    func bytes(_ count: Int64) -> String {
        count.formatted(ByteCountFormatStyle(style: .file, locale: locale))
    }

    func date(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    private func files(_ count: Int) -> String {
        count == 1 ? "1 file" : "\(count.formatted(.number.locale(locale))) files"
    }

    private func destinations(_ count: Int) -> String {
        switch count {
        case 0: "no destination"
        case 1: "1 destination"
        default: "\(count) destinations"
        }
    }
}
