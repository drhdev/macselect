import Foundation
import MacselectModel
import MacselectPorts

/// Records every request and answers with scripted results. Secrets are never recorded, only whether
/// stdin was used.
public actor RecordingProcessRunner: ProcessRunning {
    public struct Call: Hashable, Sendable {
        public var executable: String
        public var arguments: [String]
        public var usedStandardInput: Bool
        public var lowPriority: Bool
    }

    public private(set) var calls: [Call] = []
    private var responses: [(matcher: @Sendable ([String]) -> Bool, result: ProcessResult)] = []

    public init() {}

    /// Answers requests whose arguments satisfy `matcher`; the most recent matching response wins.
    public func respond(when matcher: @escaping @Sendable ([String]) -> Bool, with result: ProcessResult) {
        responses.append((matcher, result))
    }

    /// Answers requests whose first argument is `verb`, e.g. `attach`.
    public func respond(toVerb verb: String, exitCode: Int32 = 0, output: String = "", error: String = "") {
        respond(
            when: { $0.first == verb },
            with: ProcessResult(exitCode: exitCode, standardOutput: Data(output.utf8), standardError: Data(error.utf8)))
    }

    public func run(_ request: ProcessRequest) throws(MacselectError) -> ProcessResult {
        if Task.isCancelled { throw .cancelled }
        calls.append(
            Call(
                executable: request.executable.path(percentEncoded: false), arguments: request.arguments,
                usedStandardInput: request.standardInput != nil, lowPriority: request.lowPriority))
        let match = responses.last { $0.matcher(request.arguments) }
        return match?.result ?? ProcessResult(exitCode: 0, standardOutput: Data(), standardError: Data())
    }
}
