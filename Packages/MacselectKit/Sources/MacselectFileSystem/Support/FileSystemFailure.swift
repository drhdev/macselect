import Darwin
import Foundation
import MacselectModel
import os

/// Logger shared by all file system adapters.
let fileSystemLogger = Logger(subsystem: "local.macselect", category: "FileSystem")

/// Translates POSIX and Cocoa errors into `MacselectError`.
enum FileSystemFailure {
    /// Whether the failing operation read or changed the file system.
    enum Operation {
        case read
        case write
    }

    /// Maps a POSIX error code for `path`.
    static func error(errno code: Int32, path: String, operation: Operation) -> MacselectError {
        switch (code, operation) {
        case (ENOENT, .read), (ENOTDIR, .read):
            return .sourceMissing(path: path)
        case (EACCES, .read):
            return .accessDenied(path: path)
        case (EPERM, .read):
            // Privacy protection (TCC) answers with EPERM, plain permissions with EACCES.
            return .fullDiskAccessRequired(path: path)
        case (ECANCELED, _):
            return .cancelled
        case (_, .read):
            return .readFailed(path: path, detail: describe(code))
        case (_, .write):
            return .writeFailed(path: path, detail: describe(code))
        }
    }

    /// Maps any error thrown by Foundation for `path`.
    static func error(_ error: any Error, path: String, operation: Operation) -> MacselectError {
        if let macselectError = error as? MacselectError { return macselectError }
        if let code = posixCode(of: error) {
            return self.error(errno: code, path: path, operation: operation)
        }
        if operation == .read, let cocoa = error as? CocoaError {
            switch cocoa.code {
            case .fileNoSuchFile, .fileReadNoSuchFile:
                return .sourceMissing(path: path)
            case .fileReadNoPermission:
                return .accessDenied(path: path)
            default:
                break
            }
        }
        let detail = (error as NSError).localizedDescription
        switch operation {
        case .read: return .readFailed(path: path, detail: detail)
        case .write: return .writeFailed(path: path, detail: detail)
        }
    }

    /// The POSIX code behind a Foundation error, also when it is wrapped as underlying error.
    static func posixCode(of error: any Error) -> Int32? {
        if let posix = error as? POSIXError { return posix.code.rawValue }
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain { return Int32(nsError.code) }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            return posixCode(of: underlying)
        }
        return nil
    }

    /// The system's short description of a POSIX error code, for technical details in logs.
    static func describe(_ code: Int32) -> String {
        String(cString: strerror(code))
    }

    /// The file system path of a URL, without percent encoding.
    static func path(of url: URL) -> String {
        url.path(percentEncoded: false)
    }
}
