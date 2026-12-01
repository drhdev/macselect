import Foundation

/// Where app, command-line tool and helper sit inside `macselect.app` (architecture §5).
public enum AppBundleLayout {
    /// Command-line tool, relative to the app bundle.
    public static let commandLineToolPath = "Contents/Helpers/macselect"
    /// Helper binary, relative to the app bundle (`BundleProgram` of the launchd plist).
    public static let helperPath = "Contents/Library/LaunchDaemons/macselect-helper"

    /// The app bundle that contains an executable, e.g. the helper or the command-line tool.
    /// - Parameter executable: absolute path of the executable.
    /// - Returns: the innermost `.app` folder followed by `Contents/`, or `nil` outside an app bundle.
    public static func enclosingAppBundle(ofExecutable executable: URL) -> URL? {
        var components = executable.standardizedFileURL.pathComponents
        while let last = components.popLast() {
            if last.hasSuffix(".app"), components.count >= 1 {
                let bundle = NSString.path(withComponents: components + [last])
                let path = executable.standardizedFileURL.path(percentEncoded: false)
                guard path.hasPrefix(bundle + "/Contents/") else { return nil }
                return URL(filePath: bundle, directoryHint: .isDirectory)
            }
        }
        return nil
    }

    /// The binaries that may call the helper: the app itself and its command-line tool.
    public static func clientBinaries(inAppBundle bundle: URL) -> [URL] {
        [bundle, bundle.appending(path: commandLineToolPath)]
    }
}
