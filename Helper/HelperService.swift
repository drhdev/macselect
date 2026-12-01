import Foundation
import MacselectHelperProtocol

/// The exported XPC object, one per accepted connection. All checks live in `HelperCopyOperation`.
final class HelperService: NSObject, HelperXPCProtocol, Sendable {
    private let configuration: HelperConfiguration
    private let callerUID: uid_t

    init(configuration: HelperConfiguration, callerUID: uid_t) {
        self.configuration = configuration
        self.callerUID = callerUID
    }

    func version() async -> String {
        HelperConfiguration.protocolVersion
    }

    func copyAllowlisted(sourcePaths: [String], targetPaths: [String], intoMountedImage mountPoint: String)
        async throws -> Data
    {
        let operation = HelperCopyOperation(allowlistPath: configuration.allowlistPath)
        let callerUID = self.callerUID
        let outcome = await Task(priority: .utility) { () -> Result<Data, HelperFailure> in
            do throws(HelperFailure) {
                let results = try operation.run(
                    sourcePaths: sourcePaths, targetPaths: targetPaths, mountPoint: mountPoint, callerUID: callerUID)
                return .success(try HelperCopyOperation.encode(results))
            } catch {
                return .failure(error)
            }
        }.value
        switch outcome {
        case .success(let data):
            MacselectHelper.logger.info("Copied \(sourcePaths.count) files")
            return data
        case .failure(let failure):
            MacselectHelper.logger.error(
                "Request refused (\(failure.code.rawValue)): \(failure.detail, privacy: .private) \(failure.path, privacy: .private)"
            )
            throw failure.nsError
        }
    }
}
