// swift-tools-version: 6.2
// Frozen after Wave 0 (Gate G0). Changes only by the coordinator, see docs/implementation-plan.md §8.

import PackageDescription

let strictSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .treatAllWarnings(as: .error),
]

let uiSettings: [SwiftSetting] =
    strictSettings + [
        .defaultIsolation(MainActor.self),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]

/// Adapter modules implement ports and know only Model and Ports.
let adapterModules = [
    "MacselectStore",
    "MacselectDiskImage",
    "MacselectFileSystem",
    "MacselectKeychain",
    "MacselectDestinations",
    "MacselectTriggers",
]

var targets: [Target] = [
    .target(name: "MacselectModel", resources: [.process("Resources")], swiftSettings: strictSettings),
    .target(name: "MacselectPorts", dependencies: ["MacselectModel"], swiftSettings: strictSettings),
    .target(
        name: "MacselectEngine",
        dependencies: ["MacselectModel", "MacselectPorts"],
        swiftSettings: strictSettings
    ),
    .target(
        name: "MacselectHelperProtocol",
        dependencies: ["MacselectModel", "MacselectPorts"],
        swiftSettings: strictSettings
    ),
    .target(
        name: "MacselectTestSupport",
        dependencies: ["MacselectModel", "MacselectPorts"],
        swiftSettings: strictSettings
    ),
    .target(
        name: "MacselectUI",
        dependencies: ["MacselectModel", "MacselectPorts", "MacselectTestSupport"],
        resources: [.process("Resources")],
        swiftSettings: uiSettings
    ),
]

targets += adapterModules.map { name in
    .target(name: name, dependencies: ["MacselectModel", "MacselectPorts"], swiftSettings: strictSettings)
}

let allModules =
    [
        "MacselectModel", "MacselectPorts", "MacselectEngine", "MacselectHelperProtocol",
        "MacselectTestSupport", "MacselectUI",
    ] + adapterModules

targets += allModules.map { name in
    .testTarget(
        name: "\(name)Tests",
        dependencies: ([name] + ["MacselectModel", "MacselectPorts", "MacselectTestSupport"].filter { $0 != name })
            .map { .target(name: $0) },
        swiftSettings: name == "MacselectUI" ? uiSettings : strictSettings
    )
}

/// Stage 2 round trips through the engine with real adapters (Phase T step T1, decision E30).
targets.append(
    .testTarget(
        name: "MacselectIntegrationTests",
        dependencies: (["MacselectEngine", "MacselectTestSupport", "MacselectModel", "MacselectPorts"] + adapterModules)
            .map { .target(name: $0) },
        swiftSettings: strictSettings
    )
)

let package = Package(
    name: "MacselectKit",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    products: [
        .library(
            name: "MacselectKit",
            targets: ["MacselectModel", "MacselectPorts", "MacselectEngine", "MacselectHelperProtocol", "MacselectUI"]
                + adapterModules
        ),
        // Everything except UI and test support, for the command-line tool and the root helper.
        .library(
            name: "MacselectCore",
            targets: ["MacselectModel", "MacselectPorts", "MacselectEngine", "MacselectHelperProtocol"] + adapterModules
        ),
        .library(name: "MacselectTestSupport", targets: ["MacselectTestSupport"]),
    ],
    targets: targets
)
