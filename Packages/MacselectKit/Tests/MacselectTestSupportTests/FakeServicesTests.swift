import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@Suite("Fakes")
struct FakeServicesTests {
    @Test func diskImageRejectsWrongPassword() async throws {
        let fileSystem = InMemoryFileSystem()
        let images = FakeDiskImageService(fileSystem: fileSystem)
        let url = URL(filePath: "/tmp/a.sparseimage")
        _ = try await images.create(
            CreateImageRequest(url: url, volumeName: "a", sizeBytes: 1, format: .sparseImage),
            password: SecretData("richtig"))
        await #expect(throws: MacselectError.passwordIncorrect) {
            _ = try await images.attach(url, password: SecretData("falsch"))
        }
        let mounted = try await images.attach(url, password: SecretData("richtig"))
        #expect(await images.attachedCount == 1)
        try await images.detach(mounted, force: false)
        #expect(await images.attachedCount == 0)
    }

    @Test func destinationSessionsAreCounted() async throws {
        let fileSystem = InMemoryFileSystem()
        let resolver = FakeDestinationResolver(fileSystem: fileSystem)
        let destination = Destination(kind: .localFolder(SourceRef(path: "/Backups")))
        let session = try await resolver.prepare(destination)
        #expect(try await session.existingFiles().isEmpty)
        await session.release()
        #expect(await resolver.preparedCount == 1)
        #expect(await resolver.releasedCount == 1)
    }

    @Test func stubRunExecutorEndsWithOutcome() async {
        let executor = StubRunExecutor()
        let collection = SampleCollections.enpass
        var last: RunProgress?
        for await progress in executor.run(RunRequest(collection: collection, trigger: .manual)) {
            last = progress
        }
        #expect(last?.phase == .finished)
        #expect(last?.outcome == .succeeded)
        #expect(executor.receivedRequests.first?.password == nil)
    }

    @Test func stubTreeEditorInsertsIntoFolder() throws {
        let editor = StubTreeEditor()
        let (tree, folderID) = try editor.createFolder(named: "Neu", at: .root, in: [])
        let item = TreeNode.item(ItemNode(source: SourceRef(path: "~/a")))
        let updated = try editor.insert([item], at: TreePosition(parent: folderID), in: tree)
        #expect(editor.node(item.id, in: updated) == item)
        #expect(editor.remove([item.id], from: updated).first?.children?.isEmpty == true)
    }
}
