import Foundation
import MacselectHelperProtocol
import os

/// Entry point of the privileged helper (LaunchDaemon, concept §12.5).
///
/// The helper does exactly one thing: copy allowlisted root-owned files into an image macselect mounted.
/// It runs no shell and no other program. launchd starts it on demand when the app connects to its Mach
/// service; it exits again after a short idle time.
@main
enum MacselectHelper {
    static let logger = Logger(subsystem: "local.macselect", category: "Helper")

    static func main() {
        // The helper is a bare tool without Info.plist: its signing identifier names the variant.
        let identifier = Bundle.main.bundleIdentifier ?? CodeSigningIdentity.ownSigningIdentifier()
        let configuration = HelperConfiguration.forBundleIdentifier(identifier)
        guard getuid() == 0 else {
            logger.error("The helper must run as root via launchd")
            exit(EXIT_FAILURE)
        }
        AllowlistFolder.prepare(for: configuration)

        let requirement = CallerRequirement.make(for: configuration)
        if requirement == nil {
            logger.error("No trustworthy code signature to pin; every connection will be refused")
        }
        let delegate = HelperListenerDelegate(configuration: configuration, callerRequirement: requirement)
        let listener = NSXPCListener(machServiceName: configuration.machServiceName)
        if let requirement { listener.setConnectionCodeSigningRequirement(requirement) }
        listener.delegate = delegate
        listener.resume()
        logger.info("Helper \(HelperConfiguration.protocolVersion, privacy: .public) listening")
        withExtendedLifetime((listener, delegate)) {
            RunLoop.main.run()
        }
    }
}
