import Foundation
import MacselectModel
import Testing

@testable import MacselectPorts

@Suite("AppPaths")
struct AppPathsTests {
    private let support = URL(filePath: "/Users/a/Library/Application Support", directoryHint: .isDirectory)
    private let home = URL(filePath: "/Users/a", directoryHint: .isDirectory)
    private let temporary = URL(filePath: "/private/var/folders/x/T", directoryHint: .isDirectory)

    @Test func releaseUsesMacselectFolder() {
        let paths = AppPaths.resolve(
            environment: [:], applicationSupport: support, userHome: home, temporaryDirectory: temporary,
            isDevelopmentBuild: false)
        #expect(paths.root.path(percentEncoded: false) == "/Users/a/Library/Application Support/macselect/")
        #expect(paths.settingsFile.lastPathComponent == "settings.json")
    }

    @Test func developmentBuildIsSeparate() {
        let paths = AppPaths.resolve(
            environment: [:], applicationSupport: support, userHome: home, temporaryDirectory: temporary,
            isDevelopmentBuild: true)
        #expect(paths.root.lastPathComponent == "macselect-dev")
        #expect(paths.temporaryImagesDirectory.path().hasPrefix(temporary.path()))
    }

    @Test func overrideRedirectsEverything() {
        let paths = AppPaths.resolve(
            environment: ["MACSELECT_HOME": "/tmp/macselect-test-1"], applicationSupport: support, userHome: home,
            temporaryDirectory: temporary, isDevelopmentBuild: false)
        let id = CollectionID()
        for url in [
            paths.collectionsDirectory, paths.historyDirectory, paths.settingsFile, paths.temporaryImagesDirectory,
            paths.collectionFile(for: id), paths.historyFile(for: id),
        ] {
            #expect(url.path().hasPrefix("/tmp/macselect-test-1/"))
        }
        #expect(paths.userHome == home)
    }
}
