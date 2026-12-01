import Foundation

/// The names one helper installation uses: release (`local.macselect.*`) or development (`*.dev`).
///
/// App, command-line tool and helper pick the configuration from their own bundle identifier, so a
/// development build never talks to an installed release helper and the other way round.
public struct HelperConfiguration: Hashable, Sendable {
    /// Version of the XPC contract. App and helper compare it to detect an outdated installation.
    public static let protocolVersion = "1"

    /// Mach service the helper listens on; also its launchd label.
    public var machServiceName: String
    /// Root-owned allowlist file.
    public var allowlistPath: String
    /// File name of the launchd plist in `Contents/Library/LaunchDaemons/`.
    public var launchDaemonPlistName: String
    /// Signing identifiers of the programs allowed to call the helper (app and command-line tool).
    public var clientIdentifiers: [String]
    /// Signing identifier of the helper itself.
    public var helperIdentifier: String

    /// Creates a configuration from explicit names.
    public init(
        machServiceName: String, allowlistPath: String, launchDaemonPlistName: String, clientIdentifiers: [String],
        helperIdentifier: String
    ) {
        self.machServiceName = machServiceName
        self.allowlistPath = allowlistPath
        self.launchDaemonPlistName = launchDaemonPlistName
        self.clientIdentifiers = clientIdentifiers
        self.helperIdentifier = helperIdentifier
    }

    /// The installed release.
    public static let release = HelperConfiguration(
        machServiceName: HelperConstants.machServiceName,
        allowlistPath: HelperConstants.allowlistPath,
        launchDaemonPlistName: HelperConstants.launchDaemonPlistName,
        clientIdentifiers: ["local.macselect.app", "local.macselect.cli"],
        helperIdentifier: "local.macselect.helper"
    )

    /// Development and test builds (`.dev` bundle identifiers).
    public static let development = HelperConfiguration(
        machServiceName: HelperConstants.developmentMachServiceName,
        allowlistPath: HelperConstants.developmentAllowlistPath,
        launchDaemonPlistName: HelperConstants.developmentLaunchDaemonPlistName,
        clientIdentifiers: ["local.macselect.app.dev", "local.macselect.cli.dev"],
        helperIdentifier: "local.macselect.helper.dev"
    )

    /// Picks the configuration for a bundle identifier: `.dev` means development, everything else release.
    /// - Parameter bundleIdentifier: usually `Bundle.main.bundleIdentifier`.
    /// - Returns: the matching configuration.
    public static func forBundleIdentifier(_ bundleIdentifier: String?) -> HelperConfiguration {
        guard let bundleIdentifier, bundleIdentifier.hasSuffix(".dev") else { return .release }
        return .development
    }

    /// Whether this is the development configuration.
    public var isDevelopment: Bool { machServiceName == HelperConstants.developmentMachServiceName }
}
