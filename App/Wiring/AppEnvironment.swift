import CryptoKit
import Foundation
import MacselectEngine
import MacselectKeychain
import MacselectPorts
import SystemConfiguration

/// Facts about this process that decide where macselect keeps its data: bundle identifier, `MACSELECT_HOME`,
/// keychain prefix (E18) and the values written into manifests.
nonisolated struct AppEnvironment: Sendable {
    /// Bundle identifier suffix of development builds (`local.macselect.app.dev`).
    static let developmentSuffix = ".dev"
    /// Folder name prefix of isolated test homes (`macselect-test-<UUID>`, CLAUDE.md §7).
    static let testFolderPrefix = "macselect-test-"

    let bundleIdentifier: String
    let isDevelopmentBuild: Bool
    /// `true` when `MACSELECT_HOME` redirects all data into a test folder.
    let isIsolatedHome: Bool
    let paths: AppPaths
    let keychainPrefix: KeychainServicePrefix
    let runEnvironment: RunEnvironment

    /// Folder below which `hdiutil -mountrandom` mounts images (E20); inside the app's temporary root.
    var mountRoot: URL { paths.temporaryRoot.appending(path: "Mounts", directoryHint: .isDirectory) }

    /// Reads the environment of the running app. Touches nothing on disk.
    static func current(bundle: Bundle = .main, processInfo: ProcessInfo = .processInfo) -> AppEnvironment {
        let identifier = bundle.bundleIdentifier ?? "local.macselect.app"
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let computerName = SCDynamicStoreCopyComputerName(nil, nil) as String?
        return make(
            bundleIdentifier: identifier, environment: processInfo.environment,
            applicationSupport: .applicationSupportDirectory, userHome: .homeDirectory,
            temporaryDirectory: .temporaryDirectory,
            runEnvironment: RunEnvironment(
                hostName: computerName ?? processInfo.hostName, appVersion: version))
    }

    /// Derives everything from explicit inputs; pure.
    static func make(
        bundleIdentifier: String, environment: [String: String], applicationSupport: URL, userHome: URL,
        temporaryDirectory: URL, runEnvironment: RunEnvironment
    ) -> AppEnvironment {
        let isDevelopment = bundleIdentifier.hasSuffix(developmentSuffix)
        let paths = AppPaths.resolve(
            environment: environment, applicationSupport: applicationSupport, userHome: userHome,
            temporaryDirectory: temporaryDirectory, isDevelopmentBuild: isDevelopment)
        let override = environment[AppPaths.homeOverrideVariable].flatMap { $0.isEmpty ? nil : $0 }
        let prefix: KeychainServicePrefix
        if override != nil {
            prefix = .test(testIdentifier(for: paths.root))
        } else {
            prefix = isDevelopment ? .development : .release
        }
        return AppEnvironment(
            bundleIdentifier: bundleIdentifier, isDevelopmentBuild: isDevelopment, isIsolatedHome: override != nil,
            paths: paths, keychainPrefix: prefix, runEnvironment: runEnvironment)
    }

    /// The UUID of a test home: taken from a `macselect-test-<UUID>` folder name, otherwise derived from the
    /// path, so the same test folder always maps to the same keychain prefix.
    static func testIdentifier(for root: URL) -> UUID {
        let name = root.lastPathComponent
        if name.hasPrefix(testFolderPrefix), let uuid = UUID(uuidString: String(name.dropFirst(testFolderPrefix.count)))
        {
            return uuid
        }
        var bytes = Array(SHA256.hash(data: Data(root.standardizedFileURL.path(percentEncoded: false).utf8)).prefix(16))
        // RFC 9562 layout: version 8 (custom), variant 10.
        bytes[6] = (bytes[6] & 0x0F) | 0x80
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9],
                bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }
}
