import os

/// Logger shared by all destination adapters. Paths and URLs are logged with `privacy: .private`.
let destinationLogger = Logger(subsystem: "local.macselect", category: "Destinations")
