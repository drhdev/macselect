import os

/// Logger of the store module (CLAUDE.md §3: subsystem `local.macselect`, one category per module).
enum StoreLog {
    static let logger = Logger(subsystem: "local.macselect", category: "Store")
}
