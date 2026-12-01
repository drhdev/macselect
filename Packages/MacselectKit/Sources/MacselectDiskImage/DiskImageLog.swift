import os

/// Loggers of the disk image module (subsystem `local.macselect`, one category per type).
enum DiskImageLog {
    static let process = Logger(subsystem: "local.macselect", category: "DiskImage.Process")
    static let hdiutil = Logger(subsystem: "local.macselect", category: "DiskImage.Hdiutil")
}
