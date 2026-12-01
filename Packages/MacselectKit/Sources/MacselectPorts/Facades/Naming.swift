import Foundation
import MacselectModel

/// Values for file name placeholders `{collection}`, `{date:…}`, `{counter}`, `{host}`.
public struct FileNameContext: Hashable, Sendable {
    public var collectionName: String
    public var date: Date
    public var counter: Int
    public var hostName: String
    public var timeZone: TimeZone

    public init(collectionName: String, date: Date, counter: Int, hostName: String, timeZone: TimeZone) {
        self.collectionName = collectionName
        self.date = date
        self.counter = counter
        self.hostName = hostName
        self.timeZone = timeZone
    }
}

/// Renders file names from templates and removes characters not allowed on target file systems.
/// Implemented by A2.
public protocol FileNameRendering: Sendable {
    func render(_ template: String, context: FileNameContext) -> String
    /// Whether the template is usable; returns a message for the editor otherwise.
    func validate(_ template: String) -> MacselectError?
    /// Whether `fileName` could have been rendered from `template` for this collection and Mac, at any date
    /// and counter. Retention deletes only files that carry the image marker and match (E21).
    func matches(_ fileName: String, template: String, collectionName: String, hostName: String) -> Bool
}

extension FileNameRendering {
    /// Default for conformers that can't recognize their names: nothing matches, so nothing is ever deleted.
    public func matches(_ fileName: String, template: String, collectionName: String, hostName: String) -> Bool {
        false
    }
}

/// Decides which older images to delete at a destination. Only files macselect created are ever
/// candidates. Implemented by A2.
public protocol RetentionPlanning: Sendable {
    /// Returns the files to delete after `newFile` was written.
    func filesToDelete(existing: [DestinationFile], newFile: String, retention: Retention) -> [DestinationFile]
}

/// Checks limits of a destination before a run (FAT32 4 GB, free space incl. reserve). Implemented by A2.
public protocol TargetConstraintChecking: Sendable {
    /// Estimated size of the final image, used for the sparse image and space checks.
    func estimatedImageBytes(for resolved: ResolvedCollection, action: Action) -> Int64
    /// Problems that prevent writing to this volume; empty when everything fits.
    func problems(imageBytes: Int64, volume: VolumeInfo, destinationName: String, fileName: String)
        -> [MacselectError]
}
