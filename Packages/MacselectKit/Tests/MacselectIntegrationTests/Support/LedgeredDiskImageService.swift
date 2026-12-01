import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

/// Wraps the real disk image service and records every image in the ledger **before** hdiutil creates or
/// attaches it (plan §9), so `cleanup.sh` can detach and delete it even if the test process dies.
/// Paths outside the test folder are refused before anything is created.
struct LedgeredDiskImageService: DiskImageServicing {
    let base: any DiskImageServicing
    /// Every image must live below this folder (a `TestDirectory`).
    let testFolder: URL

    func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        try record(.image, identifier: request.volumeName, path: request.url)
        return try await base.create(request, password: password)
    }

    func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage {
        try record(.image, identifier: image.lastPathComponent, path: image)
        return try await base.attach(image, password: password)
    }

    func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError) {
        try await base.detach(mounted, force: force)
    }

    func convert(_ request: ConvertImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        // The conversion attaches the source read-only and writes the destination.
        try record(.image, identifier: request.source.lastPathComponent, path: request.source)
        try record(.file, identifier: request.destination.lastPathComponent, path: request.destination)
        return try await base.convert(request, password: password)
    }

    func verify(_ image: URL, password: SecretData) async throws(MacselectError) {
        try await base.verify(image, password: password)
    }

    func changePassword(of image: URL, from old: SecretData, to new: SecretData) async throws(MacselectError) {
        try await base.changePassword(of: image, from: old, to: new)
    }

    func compact(_ image: URL, password: SecretData) async throws(MacselectError) {
        try await base.compact(image, password: password)
    }

    func attachedImages() async throws(MacselectError) -> [MountedImage] {
        try await base.attachedImages()
    }

    // MARK: Helpers

    private func record(_ kind: TestLedger.Kind, identifier: String, path: URL) throws(MacselectError) {
        guard IntegrationEnvironment.isInside(path, folder: testFolder) else {
            throw .writeFailed(path: path.path(percentEncoded: false), detail: "Outside the test folder; refused.")
        }
        do {
            try TestLedger.record(kind: kind, identifier: identifier, path: path)
        } catch {
            throw .writeFailed(path: path.path(percentEncoded: false), detail: error.description)
        }
    }
}
