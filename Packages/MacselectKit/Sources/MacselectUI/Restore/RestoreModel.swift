import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// Restore window state: open an image, read its manifest, search, reveal and restore files
/// (concept §6.3). Everything goes through `DiskImageServicing`, `FileWriting`, `FileCopying` and
/// `SecretStoring`; nothing in the image is ever changed.
@Observable
final class RestoreModel {
    /// One manifest entry as a table row; the target path is unique inside an image.
    struct Row: Identifiable, Hashable {
        var id: String { entry.targetPath }
        let entry: ManifestEntry
    }

    /// An image that is attached and whose manifest was read.
    struct OpenedImage: Hashable {
        let mounted: MountedImage
        let manifest: Manifest
    }

    @ObservationIgnored let appModel: AppModel
    private var services: ServiceContainer { appModel.services }

    private(set) var imageURL: URL?
    /// Entered when the image does not use the stored default password.
    var password = ""
    private(set) var opened: OpenedImage?
    private(set) var isWorking = false
    var error: MacselectError?

    var searchText = "" { didSet { updateRows() } }
    private(set) var rows: [Row] = []
    var selection: Set<Row.ID> = []
    /// Files written by the last restore, for "Show in Finder".
    private(set) var restoredURLs: [URL] = []
    /// Restored files whose checksum did not match the manifest.
    private(set) var mismatchedFiles: [String] = []

    /// - Parameters:
    ///   - appModel: the shared app state and services.
    ///   - opened: an already opened image, for previews.
    init(appModel: AppModel, opened: OpenedImage? = nil) {
        self.appModel = appModel
        self.opened = opened
        updateRows()
    }

    // MARK: Opening and closing

    /// Picks an image; closes the one that is open.
    func choose(_ url: URL) async {
        await close()
        imageURL = url
        password = ""
        error = nil
    }

    /// Attaches the chosen image read-only via the port and reads its manifest. Without an entered
    /// password the current default password from the keychain is tried.
    func open() async {
        guard let imageURL, opened == nil else { return }
        isWorking = true
        defer { isWorking = false }
        do throws(MacselectError) {
            let secret = try await passwordForOpening()
            let mounted = try await services.diskImages.attach(imageURL, password: secret)
            password = ""
            do throws(MacselectError) {
                let manifestURL = ManifestReader.manifestURL(in: mounted.mountPoint)
                let data = try await services.fileWriter.readData(at: manifestURL)
                let manifest = try ManifestReader.decode(data, from: manifestURL)
                opened = OpenedImage(mounted: mounted, manifest: manifest)
                selection = []
                restoredURLs = []
                mismatchedFiles = []
                updateRows()
            } catch {
                try? await services.diskImages.detach(mounted, force: false)
                throw error
            }
        } catch {
            self.error = error
        }
    }

    /// Detaches the open image. Called when the window closes or another image is chosen.
    func close() async {
        guard let opened else { return }
        self.opened = nil
        rows = []
        selection = []
        do throws(MacselectError) {
            try await services.diskImages.detach(opened.mounted, force: false)
        } catch {
            try? await services.diskImages.detach(opened.mounted, force: true)
        }
    }

    private func passwordForOpening() async throws(MacselectError) -> SecretData {
        if !password.isEmpty { return SecretData(password) }
        let version = appModel.settings.defaultPasswordVersion
        guard version > 0,
            let stored = try await services.secrets.secret(for: .imagePassword(.default, version: version))
        else { throw .passwordMissing }
        return stored
    }

    // MARK: Search

    /// Case- and diacritic-insensitive match on the path inside the image and the original path.
    static func matches(_ entry: ManifestEntry, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return entry.targetPath.range(of: trimmed, options: options) != nil
            || entry.originalPath.range(of: trimmed, options: options) != nil
    }

    private func updateRows() {
        guard let opened else {
            rows = []
            return
        }
        rows = opened.manifest.entries.filter { Self.matches($0, query: searchText) }.map(Row.init)
        selection.formIntersection(rows.map(\.id))
    }

    var selectedEntries: [ManifestEntry] {
        rows.filter { selection.contains($0.id) }.map(\.entry)
    }

    // MARK: Finder and restore

    /// Locations of the selected files inside the mounted image.
    func imageURLs(of entries: [ManifestEntry]) -> [URL] {
        guard let opened else { return [] }
        return entries.map { opened.mounted.mountPoint.appending(path: $0.targetPath) }
    }

    /// Copies entries out of the image, to their original location or into `folder`. Never overwrites:
    /// taken names get " (restored)". Checksums are compared with the manifest.
    /// - Returns: the written files.
    @discardableResult
    func restore(_ entries: [ManifestEntry], into folder: URL? = nil) async -> [URL] {
        guard let opened, !entries.isEmpty else { return [] }
        isWorking = true
        defer { isWorking = false }
        var written: [URL] = []
        var mismatched: [String] = []
        let fileSystem = services.fileSystem
        do throws(MacselectError) {
            for entry in entries {
                let preferred =
                    folder.map { RestoreTarget.url(of: entry, in: $0) }
                    ?? RestoreTarget.originalURL(of: entry, home: services.paths.userHome)
                guard
                    let target = await RestoreTarget.freeURL(
                        for: preferred, exists: { await fileSystem.itemExists(at: $0) })
                else { throw .writeFailed(path: preferred.path(percentEncoded: false), detail: "no free name") }
                try await services.fileWriter.createDirectory(at: target.deletingLastPathComponent(), ownerOnly: false)
                let source = opened.mounted.mountPoint.appending(path: entry.targetPath)
                let result = try await services.fileCopier.copyFile(from: source, to: target, progress: { _ in })
                if result.sha256 != entry.sha256 { mismatched.append(entry.targetPath) }
                written.append(target)
            }
        } catch {
            self.error = error
        }
        restoredURLs = written
        mismatchedFiles = mismatched
        if let first = mismatched.first, error == nil {
            error = .checksumMismatch(fileName: first)
        }
        return written
    }
}
