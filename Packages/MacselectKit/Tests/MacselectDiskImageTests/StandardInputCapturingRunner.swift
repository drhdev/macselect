import Foundation
import MacselectModel
import MacselectPorts

/// Test-only runner that keeps the stdin bytes of each call, to check the passphrase framing.
/// It never starts a process.
actor StandardInputCapturingRunner: ProcessRunning {
    private(set) var inputs: [[UInt8]?] = []
    private let outputs: [String: String]

    /// - Parameter outputs: standard output per hdiutil verb (first argument); empty for other verbs.
    init(outputs: [String: String] = [:]) {
        self.outputs = outputs
    }

    func run(_ request: ProcessRequest) throws(MacselectError) -> ProcessResult {
        inputs.append(request.standardInput.map { secret in secret.withUnsafeBytes { Array($0) } })
        let output = request.arguments.first.flatMap { outputs[$0] } ?? ""
        return ProcessResult(exitCode: 0, standardOutput: Data(output.utf8), standardError: Data())
    }
}
