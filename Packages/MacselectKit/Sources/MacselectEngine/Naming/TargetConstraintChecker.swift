import Foundation
import MacselectModel
import MacselectPorts

/// Checks the limits of a destination before a run (concept §7.3 step 2, §12.2): the FAT32 limit of 4 GB per
/// file and the free space including a safety reserve.
public struct TargetConstraintChecker: TargetConstraintChecking {
    /// Space every file and folder takes beyond its content: rounding up to the 4 KiB block plus metadata.
    public static let blockSize: Int64 = 4096
    public static let metadataBytesPerEntry: Int64 = 1024
    /// Room for the APFS structures of a small volume, `README.txt` and `manifest.json`.
    public static let fixedOverheadBytes: Int64 = 32 * 1024 * 1024
    /// Extra room in the image: 10 % of the content.
    public static let imageReservePercent: Int64 = 10
    /// Free space that must remain on the destination: 5 % of the image, at least 100 MB.
    public static let minimumFreeBytes: Int64 = 100_000_000
    public static let freeSpaceReservePercent: Int64 = 5

    public init() {}

    /// An upper bound for the image: content rounded to blocks, metadata per entry, fixed overhead and a
    /// 10 % reserve. Compression is not credited because its effect is unknown before the run, so the value
    /// also fits as size of the sparse image (`hdiutil create -size`). The same estimate applies to both
    /// modes; a continuous sparse bundle only grows as far as needed.
    public func estimatedImageBytes(for resolved: ResolvedCollection, action: Action) -> Int64 {
        var content: Int64 = 0
        for entry in resolved.includedEntries {
            let size = entry.isDirectory ? 0 : max(entry.size, 0)
            content = Self.adding(content, Self.roundedUpToBlock(size), Self.metadataBytesPerEntry)
        }
        let reserve = content / 100 * Self.imageReservePercent
        return Self.adding(content, reserve, Self.fixedOverheadBytes)
    }

    /// Problems that prevent writing an image of `imageBytes` to `volume`; empty when it fits.
    /// For the local temporary folder, pass twice the image size (sparse image plus converted DMG).
    public func problems(imageBytes: Int64, volume: VolumeInfo, destinationName: String, fileName: String)
        -> [MacselectError]
    {
        let bytes = max(imageBytes, 0)
        var problems: [MacselectError] = []
        if let limit = volume.fileSystem.maximumFileSize, bytes > limit {
            problems.append(
                .fileTooLargeForFileSystem(fileName: fileName, fileSystem: volume.fileSystem.displayName))
        }
        let required = Self.adding(bytes, requiredReserve(forImageBytes: bytes))
        if volume.availableBytes < required {
            problems.append(
                .insufficientSpace(volume: destinationName, missingBytes: required - max(volume.availableBytes, 0)))
        }
        return problems
    }

    /// Free space that must remain after writing an image of `imageBytes`.
    public func requiredReserve(forImageBytes imageBytes: Int64) -> Int64 {
        max(Self.minimumFreeBytes, max(imageBytes, 0) / 100 * Self.freeSpaceReservePercent)
    }

    // MARK: - Helpers

    private static func roundedUpToBlock(_ size: Int64) -> Int64 {
        let (blocks, remainder) = size.quotientAndRemainder(dividingBy: blockSize)
        let (rounded, overflow) = (remainder == 0 ? blocks : blocks + 1).multipliedReportingOverflow(by: blockSize)
        return overflow ? .max : rounded
    }

    /// Saturating sum, so absurd sizes report "too large" instead of overflowing.
    private static func adding(_ values: Int64...) -> Int64 {
        values.reduce(0) { sum, value in
            let (result, overflow) = sum.addingReportingOverflow(value)
            return overflow ? .max : result
        }
    }
}
