import Foundation
import MacselectModel
import MacselectPorts

/// Parses the `-plist` output of `hdiutil`.
enum HdiutilPropertyList {
    /// One `system-entities` element.
    struct Entity: Hashable {
        var devicePath: String
        var mountPoint: String?
    }

    /// `create` and `convert` print an array with the paths of the created images.
    static func createdPaths(_ data: Data, operation: String) throws(MacselectError) -> [URL] {
        guard let paths = try object(data, operation: operation) as? [String] else {
            throw .diskImageFailed(operation: operation, detail: "Unexpected output: no list of created images.")
        }
        return paths.map { URL(filePath: $0) }
    }

    /// `attach` prints a dictionary with `system-entities`.
    static func mountedImage(_ data: Data, image: URL) throws(MacselectError) -> MountedImage {
        guard let dictionary = try object(data, operation: "attach") as? [String: Any],
            let mounted = mountedImage(from: dictionary, image: image)
        else {
            throw .diskImageFailed(operation: "attach", detail: "Unexpected output: no mounted volume.")
        }
        return mounted
    }

    /// `info` prints a dictionary with `images`; only images with a mounted volume are returned.
    static func attachedImages(_ data: Data) throws(MacselectError) -> [MountedImage] {
        guard let dictionary = try object(data, operation: "info") as? [String: Any] else {
            throw .diskImageFailed(operation: "info", detail: "Unexpected output: no dictionary.")
        }
        let images = dictionary["images"] as? [[String: Any]] ?? []
        return images.compactMap { image in
            guard let path = image["image-path"] as? String else { return nil }
            return mountedImage(from: image, image: URL(filePath: path))
        }
    }

    // MARK: Helpers

    private static func object(_ data: Data, operation: String) throws(MacselectError) -> Any {
        do {
            return try PropertyListSerialization.propertyList(
                from: propertyListPart(of: data), options: [], format: nil)
        } catch {
            throw .diskImageFailed(operation: operation, detail: "Unreadable property list output.")
        }
    }

    /// The output from the XML declaration (or `<plist`) on; text a newer hdiutil prints before it, such as a
    /// deprecation notice, is ignored.
    static func propertyListPart(of data: Data) -> Data {
        for marker in ["<?xml", "<plist"] {
            if let range = data.firstRange(of: Data(marker.utf8)) {
                return data[range.lowerBound...]
            }
        }
        return data
    }

    static func entities(_ dictionary: [String: Any]) -> [Entity] {
        let raw = dictionary["system-entities"] as? [[String: Any]] ?? []
        return raw.compactMap { entity in
            guard let device = entity["dev-entry"] as? String else { return nil }
            return Entity(devicePath: device, mountPoint: entity["mount-point"] as? String)
        }
    }

    /// The whole disk (`/dev/diskN`, no slice) is the device to detach; detaching it detaches all slices
    /// and the synthesized APFS container.
    private static func mountedImage(from dictionary: [String: Any], image: URL) -> MountedImage? {
        let entities = entities(dictionary)
        guard let mountPoint = entities.lazy.compactMap(\.mountPoint).first,
            let device = entities.first(where: { isWholeDisk($0.devicePath) }) ?? entities.first
        else { return nil }
        return MountedImage(
            imageURL: image, mountPoint: URL(filePath: mountPoint, directoryHint: .isDirectory),
            devicePath: device.devicePath)
    }

    static func isWholeDisk(_ devicePath: String) -> Bool {
        let prefix = "/dev/disk"
        guard devicePath.hasPrefix(prefix) else { return false }
        let number = devicePath.dropFirst(prefix.count)
        return !number.isEmpty && number.allSatisfy(\.isASCIIDigit)
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
