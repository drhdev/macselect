import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Preview context for the source browser: `ServiceContainer.preview` with a small in-memory home folder
/// and an editor showing the Enpass sample collection. Touches nothing on disk.
struct SourcePreviewData: PreviewModifier {
    struct Context {
        var services: ServiceContainer
        var editor: EditorModel
    }

    static func makeSharedContext() async -> Context {
        var services = ServiceContainer.preview
        let home = services.paths.userHome
        let fileSystem = InMemoryFileSystem()
        await populate(fileSystem, home: SourcePath.key(home))
        services.fileSystem = fileSystem
        let editor = EditorModel(sourceLocation: SourcePath.folder(home.appending(path: "Documents/Enpass/Backups")))
        editor.collection = SampleCollections.enpass
        editor.sourceBackStack = [SourcePath.folder(home), SourcePath.folder(home.appending(path: "Documents"))]
        editor.sourceTabs.append(EditorModel.SourceTab(location: SourcePath.folder(home.appending(path: ".ssh"))))
        return Context(services: services, editor: editor)
    }

    func body(content: Content, context: Context) -> some View {
        content
            .environment(\.services, context.services)
            .environment(context.editor)
    }

    private static func populate(_ fileSystem: InMemoryFileSystem, home: String) async {
        let day: TimeInterval = 86_400
        let base = Date(timeIntervalSince1970: 1_796_000_000)
        for (index, date) in ["2026-10-01", "2026-11-15", "2026-11-30"].enumerated() {
            await fileSystem.addFile(
                "\(home)/Documents/Enpass/Backups/Vault_\(date).enpassbackup", size: 2_400_000 + index * 1_000,
                modified: base.addingTimeInterval(Double(index - 2) * 14 * day))
        }
        await fileSystem.addFile("\(home)/Documents/Enpass/Backups/Notes.txt", size: 1_200)
        await fileSystem.addFile("\(home)/Documents/Invoice.pdf", size: 82_000)
        await fileSystem.addDirectory("\(home)/Documents/Photos.photoslibrary")
        await fileSystem.addFile("\(home)/.zshrc", size: 3_100)
        await fileSystem.addFile("\(home)/.ssh/config", size: 640)
        await fileSystem.addFile("\(home)/.ssh/id_ed25519.pub", size: 96)
        await fileSystem.addFile("\(home)/Library/Preferences/in.sinew.Enpass-Desktop.plist", size: 4_000)
        await fileSystem.addDirectory("\(home)/Library/Application Support/Enpass")
        await fileSystem.addDirectory("\(home)/Desktop")
        await fileSystem.addFile("/etc/hosts", size: 210, access: .needsRoot)
        await fileSystem.addDirectory("/Volumes/KEY-01")
    }
}

extension PreviewTrait where T == Preview.ViewTraits {
    /// The source browser's preview data.
    static var sourceBrowser: Self { .modifier(SourcePreviewData()) }
}
