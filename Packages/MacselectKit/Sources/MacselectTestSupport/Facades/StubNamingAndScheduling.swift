import Foundation
import MacselectModel
import MacselectPorts

/// Replaces `{collection}` and keeps everything else. For previews.
public final class StubFileNameRenderer: FileNameRendering, Sendable {
    public init() {}

    public func render(_ template: String, context: FileNameContext) -> String {
        template.replacing("{collection}", with: context.collectionName)
    }

    public func validate(_ template: String) -> MacselectError? { nil }

    /// Matches exactly the name `render` produces for this collection, ignoring case.
    public func matches(_ fileName: String, template: String, collectionName: String, hostName: String) -> Bool {
        let rendered = template.replacing("{collection}", with: collectionName)
        return fileName.caseInsensitiveCompare(rendered) == .orderedSame
    }
}

/// Deletes nothing.
public final class StubRetentionPlanner: RetentionPlanning, Sendable {
    public init() {}

    public func filesToDelete(existing: [DestinationFile], newFile: String, retention: Retention)
        -> [DestinationFile]
    { [] }
}

/// Estimates the image as large as the content and reports configured problems.
public final class StubConstraintChecker: TargetConstraintChecking, Sendable {
    private let fixedProblems: [MacselectError]

    public init(problems: [MacselectError] = []) {
        fixedProblems = problems
    }

    public func estimatedImageBytes(for resolved: ResolvedCollection, action: Action) -> Int64 {
        resolved.totalBytes
    }

    public func problems(imageBytes: Int64, volume: VolumeInfo, destinationName: String, fileName: String)
        -> [MacselectError]
    {
        fixedProblems
    }
}

/// Always answers "one day later" and no missed run.
public final class StubScheduleCalculator: ScheduleCalculating, Sendable {
    public init() {}

    public func nextOccurrence(of schedule: Schedule, after date: Date, calendar: Calendar) -> Date? {
        calendar.date(byAdding: .day, value: 1, to: date)
    }

    public func missedOccurrence(of schedule: Schedule, lastRun: Date?, now: Date, calendar: Calendar) -> Date? {
        nil
    }
}

/// Records which collections the coordinator was given.
public actor RecordingTriggerCoordinator: TriggerCoordinating {
    public private(set) var collections: [BackupCollection] = []
    public private(set) var isStarted = false

    public init() {}

    public func start(with collections: [BackupCollection]) {
        self.collections = collections
        isStarted = true
    }

    public func collectionsDidChange(_ collections: [BackupCollection]) {
        self.collections = collections
    }

    public func stop() {
        isStarted = false
    }
}
