import Foundation
import MacselectModel
import MacselectPorts

/// Test-only runner that keeps the stdin bytes of each call, to check the passphrase framing.
/// It never starts a process.
actor StandardInputCapturingRunner: ProcessRunning {
    private(set) var inputs: [[UInt8]?] = []
    private let result: ProcessResult

    init(output: String = "") {
        result = ProcessResult(exitCode: 0, standardOutput: Data(output.utf8), standardError: Data())
    }

    func run(_ request: ProcessRequest) throws(MacselectError) -> ProcessResult {
        inputs.append(request.standardInput.map { secret in secret.withUnsafeBytes { Array($0) } })
        return result
    }
}
