import Foundation
import MacselectModel
import MacselectPorts

/// Maps a failed `hdiutil` call to `MacselectError`. hdiutil writes messages such as
/// `hdiutil: attach failed - Authentication error`; they never contain a passphrase.
enum HdiutilErrorMapping {
    enum Operation: String {
        case create, attach, detach, convert, verify, chpass, compact, info
    }

    /// Longest detail kept for logs.
    static let maximumDetailLength = 500

    /// - Parameters:
    ///   - result: the result of a call with an exit code other than 0.
    ///   - operation: the hdiutil verb.
    ///   - image: the image (or for `convert` the destination) the call worked on.
    /// - Returns: the most specific error for the message, `.diskImageFailed` otherwise.
    static func error(for result: ProcessResult, operation: Operation, image: URL?) -> MacselectError {
        let detail = detailText(result)
        let lowercased = detail.lowercased()
        let path = image.map { $0.path(percentEncoded: false) } ?? ""

        if lowercased.contains("authentication error") || lowercased.contains("incorrect passphrase") {
            return .passwordIncorrect
        }
        if lowercased.contains("no space left on device") {
            return .diskImageFailed(operation: operation.rawValue, detail: detail)
        }
        if lowercased.contains("file exists"), operation == .create || operation == .convert {
            return .writeFailed(path: path, detail: detail)
        }
        if lowercased.contains("no such file or directory"), let image {
            switch operation {
            case .create, .convert:
                return .writeFailed(path: image.deletingLastPathComponent().path(percentEncoded: false), detail: detail)
            case .attach, .verify, .chpass, .compact:
                return .sourceMissing(path: path)
            case .detach, .info:
                break
            }
        }
        if operation == .verify, let image {
            return .verificationFailed(fileName: image.lastPathComponent)
        }
        return .diskImageFailed(operation: operation.rawValue, detail: detail)
    }

    /// Standard error (or output if error is empty), trimmed and shortened, with the exit code.
    static func detailText(_ result: ProcessResult) -> String {
        let errorText = withoutDeprecationNotices(String(decoding: result.standardError, as: UTF8.self))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let text =
            errorText.isEmpty
            ? String(decoding: result.standardOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            : errorText
        let shortened = text.count > maximumDetailLength ? String(text.prefix(maximumDetailLength)) + "…" : text
        return shortened.isEmpty ? "exit code \(result.exitCode)" : "\(shortened) (exit code \(result.exitCode))"
    }

    /// macOS 27 prints deprecation notices for several hdiutil verbs on stderr (recommending `diskutil image`).
    /// They are not errors (only the exit code decides) and would hide the real message, so they are dropped.
    static func withoutDeprecationNotices(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.localizedCaseInsensitiveContains("deprecat") }
            .joined(separator: "\n")
    }
}
