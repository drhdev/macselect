import Foundation
import MacselectHelperProtocol

/// The code signing requirement every caller must meet (see `CodeSigningRequirement` for the format).
///
/// - Signed with the local certificate (release, or a development build signed by `build.sh`): the caller
///   must have the app's or the command-line tool's identifier and the same leaf certificate as the helper.
/// - Ad hoc signed development build: the caller must be exactly the app or command-line tool of the bundle
///   the helper was started from (`cdhash`). This only works for the `SMAppService` installation, where
///   launchd runs the helper inside the app bundle.
/// - Anything else (an ad hoc release, a copied ad hoc helper): `nil`, every connection is refused.
enum CallerRequirement {
    static func make(for configuration: HelperConfiguration) -> String? {
        let hasCertificate = CodeSigningIdentity.ownLeafCertificateSHA1() != nil
        guard hasCertificate || configuration.isDevelopment else { return nil }
        let appBundle = Bundle.main.executableURL.flatMap(AppBundleLayout.enclosingAppBundle(ofExecutable:))
        let clients = appBundle.map(AppBundleLayout.clientBinaries(inAppBundle:)) ?? []
        return CodeSigningIdentity.requirement(
            forCounterpart: configuration.clientIdentifiers, counterpartBinaries: clients)
    }
}
