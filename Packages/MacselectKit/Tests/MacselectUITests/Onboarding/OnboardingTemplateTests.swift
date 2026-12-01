import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Setup assistant templates")
struct OnboardingTemplateTests {
    private func makeModel(fileSystem: InMemoryFileSystem) -> OnboardingModel {
        var services = ServiceContainer.preview(collections: [])
        services.fileSystem = fileSystem
        return OnboardingModel(appModel: AppModel(services: services))
    }

    private func items(_ nodes: [TreeNode]) -> [ItemNode] {
        TargetTreeLookup.allNodes(in: nodes).compactMap { node in
            if case .item(let item) = node { return item }
            return nil
        }
    }

    @Test func everyTemplateOfTheConceptIsOffered() {
        #expect(
            Set(OnboardingSuggestion.allCases) == [
                .sshKeys, .gnuPG, .dotfiles, .shellHistory, .enpassExport, .vpnProfiles, .licenseFiles,
                .appPreferences,
            ])
        for suggestion in OnboardingSuggestion.allCases {
            #expect(!suggestion.candidatePaths.isEmpty)
            #expect(suggestion.candidatePaths.allSatisfy { $0.hasPrefix("~/") })
        }
    }

    @Test func onlyTemplatesWithFilesOnThisMacAreAvailable() async {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addDirectory("/Users/preview/.gnupg")
        await fileSystem.addFile("/Users/preview/.zsh_history", contents: Data())
        let model = makeModel(fileSystem: fileSystem)
        await model.loadSuggestionAvailability()
        #expect(model.isAvailable(.gnuPG))
        #expect(model.isAvailable(.shellHistory))
        for suggestion in [OnboardingSuggestion.sshKeys, .dotfiles, .enpassExport, .vpnProfiles, .licenseFiles] {
            #expect(!model.isAvailable(suggestion))
        }
        #expect(!model.isAvailable(.appPreferences))
        #expect(model.availableAppPreferences.isEmpty)
    }

    @Test func gnuPGLeavesOutSocketsAndLocks() throws {
        let item = try #require(items(OnboardingSuggestion.gnuPG.nodes(existingPaths: ["~/.gnupg"])).first)
        #expect(item.source.path == "~/.gnupg")
        #expect(item.exclude.contains("S.*"))
        #expect(item.exclude.contains("*.lock"))
    }

    @Test func vpnProfilesGetReadableNames() {
        let present: Set<String> = [
            "~/Library/Application Support/Tunnelblick/Configurations",
            "~/Library/Application Support/Viscosity/OpenVPN",
        ]
        let nodes = OnboardingSuggestion.vpnProfiles.nodes(existingPaths: present)
        #expect(items(nodes).map(\.targetName) == ["Tunnelblick", "Viscosity"])
    }

    @Test func enpassPrefersADedicatedExportFolder() throws {
        let dedicated = OnboardingSuggestion.enpassExport.nodes(
            existingPaths: ["~/Documents/Enpass Exports", "~/Documents"])
        guard case .rule(let rule) = dedicated.first else {
            Issue.record("expected a rule")
            return
        }
        #expect(rule.rule.source.path == "~/Documents/Enpass Exports")
        #expect(rule.rule.patterns.contains("*.json"))

        guard case .rule(let documents) = OnboardingSuggestion.enpassExport.nodes(existingPaths: ["~/Documents"]).first
        else {
            Issue.record("expected a rule")
            return
        }
        #expect(documents.rule.patterns.allSatisfy { $0.hasPrefix("Enpass") })
    }

    @Test func appSettingsContainOnlyTheChosenExistingApps() async {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/Users/preview/Library/Preferences/com.apple.Terminal.plist", contents: Data())
        await fileSystem.addFile("/Users/preview/Library/Preferences/com.googlecode.iterm2.plist", contents: Data())
        let model = makeModel(fileSystem: fileSystem)
        await model.loadSuggestionAvailability()
        #expect(model.availableAppPreferences.map(\.name) == ["Terminal", "iTerm2"])

        model.setAppPreferences([
            "~/Library/Preferences/com.googlecode.iterm2.plist", "~/Library/Preferences/com.apple.finder.plist",
        ])
        #expect(model.isAdded(.appPreferences))
        #expect(model.selectedAppPreferencePaths == ["~/Library/Preferences/com.googlecode.iterm2.plist"])

        model.setAppPreferences([])
        #expect(!model.isAdded(.appPreferences))
    }
}
