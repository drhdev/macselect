import Foundation
import Testing

@testable import MacselectHelperProtocol

@Suite("Helper support types")
struct HelperSupportTests {
    @Test func picksConfigurationByBundleIdentifier() {
        #expect(HelperConfiguration.forBundleIdentifier("local.macselect.app.dev") == .development)
        #expect(HelperConfiguration.forBundleIdentifier("local.macselect.helper.dev") == .development)
        #expect(HelperConfiguration.forBundleIdentifier("local.macselect.app") == .release)
        #expect(HelperConfiguration.forBundleIdentifier(nil) == .release)
        #expect(HelperConfiguration.development.isDevelopment)
        #expect(!HelperConfiguration.release.isDevelopment)
        #expect(HelperConfiguration.development.allowlistPath == HelperConstants.developmentAllowlistPath)
    }

    @Test func failureSurvivesTheTripThroughNSError() {
        let failure = HelperFailure(.notAMacselectImage, path: "/m", detail: "not nobrowse")
        #expect(HelperFailure(failure.nsError) == failure)
        #expect(HelperFailure(NSError(domain: NSCocoaErrorDomain, code: 4097)) == nil)
        #expect(HelperFailure(NSError(domain: HelperConstants.errorDomain, code: 99)) == nil)
    }

    @Test func findsTheEnclosingAppBundle() {
        let helper = URL(filePath: "/Applications/macselect.app/Contents/Library/LaunchDaemons/macselect-helper")
        #expect(
            AppBundleLayout.enclosingAppBundle(ofExecutable: helper)?.path(percentEncoded: false)
                == "/Applications/macselect.app/")
        let cli = URL(filePath: "/x/macselect Dev.app/Contents/Helpers/macselect")
        #expect(
            AppBundleLayout.enclosingAppBundle(ofExecutable: cli)?.path(percentEncoded: false)
                == "/x/macselect Dev.app/")
        let installed = URL(filePath: "/Library/PrivilegedHelperTools/local.macselect.helper")
        #expect(AppBundleLayout.enclosingAppBundle(ofExecutable: installed) == nil)
        #expect(AppBundleLayout.enclosingAppBundle(ofExecutable: URL(filePath: "/x/y.app")) == nil)
    }

    @Test func listsClientBinaries() {
        let bundle = URL(filePath: "/Applications/macselect.app", directoryHint: .isDirectory)
        #expect(
            AppBundleLayout.clientBinaries(inAppBundle: bundle).map { $0.path(percentEncoded: false) } == [
                "/Applications/macselect.app/", "/Applications/macselect.app/Contents/Helpers/macselect",
            ])
    }

    @Test func interfaceAllowsOnlyStringArrays() {
        let interface = HelperXPCInterface.make()
        let selector = #selector(HelperXPCProtocol.copyAllowlisted(sourcePaths:targetPaths:intoMountedImage:))
        let classes = interface.classes(for: selector, argumentIndex: 0, ofReply: false)
        #expect(classes.count == 2)
    }
}
