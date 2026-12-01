import Foundation
import MacselectPorts

/// Argument lists for `/usr/bin/hdiutil`. Pure functions; they never contain a passphrase,
/// every passphrase goes through `-stdinpass` (or `-oldstdinpass`/`-newstdinpass`).
enum HdiutilArguments {
    static let encryption = "AES-256"
    static let fileSystem = "APFS"

    /// `create -size <n>k -fs APFS -type SPARSE|SPARSEBUNDLE -encryption AES-256 -stdinpass -volname <name> -plist <path>`
    static func create(_ request: CreateImageRequest) -> [String] {
        [
            "create",
            "-size", sizeSpecifier(bytes: request.sizeBytes),
            "-fs", fileSystem,
            "-type", imageType(request.format),
            "-encryption", encryption,
            "-stdinpass",
            "-volname", request.volumeName,
            "-plist",
            path(request.url),
        ]
    }

    /// `attach -nobrowse -mountrandom <root> -owners on -stdinpass -plist <image>`
    ///
    /// `-owners on` keeps file permissions inside the image as copied (concept 4.5, metadata).
    static func attach(_ image: URL, mountRoot: URL) -> [String] {
        [
            "attach",
            "-nobrowse",
            "-mountrandom", path(mountRoot),
            "-owners", "on",
            "-stdinpass",
            "-plist",
            path(image),
        ]
    }

    /// `detach <device> [-force]`
    static func detach(devicePath: String, force: Bool) -> [String] {
        ["detach", devicePath] + (force ? ["-force"] : [])
    }

    /// `attach -readonly -nobrowse -mountrandom <root> -owners on -stdinpass -plist <image>`
    ///
    /// Opens the encrypted source of a conversion; the passphrase on stdin unlocks it.
    static func attachReadOnly(_ image: URL, mountRoot: URL) -> [String] {
        [
            "attach",
            "-readonly",
            "-nobrowse",
            "-mountrandom", path(mountRoot),
            "-owners", "on",
            "-stdinpass",
            "-plist",
            path(image),
        ]
    }

    /// `create -srcfolder <mounted source> -format ULFO|UDRO -fs APFS -volname <name> -encryption AES-256
    /// -stdinpass -anyowners -noatomic -plist <destination>`
    ///
    /// Builds the final read-only image from the attached (already unlocked) source volume, so hdiutil
    /// reads exactly one passphrase from stdin: the one for the new image. `hdiutil convert` of an encrypted
    /// source into an encrypted destination would need two passphrases, but `-stdinpass` reads only one
    /// (T1 run 1: "convert canceled"). `-noatomic` writes directly to the destination, so the cleanup of a
    /// cancelled run finds every partial file there.
    static func createFromFolder(
        _ folder: URL, volumeName: String, format: FinalImageFormat, destination: URL
    ) -> [String] {
        [
            "create",
            "-srcfolder", path(folder),
            "-format", imageFormat(format),
            "-fs", fileSystem,
            "-volname", volumeName,
            "-encryption", encryption,
            "-stdinpass",
            "-anyowners",
            "-noatomic",
            "-plist",
            path(destination),
        ]
    }

    /// `verify -stdinpass <image>`
    static func verify(_ image: URL) -> [String] {
        ["verify", "-stdinpass", path(image)]
    }

    /// `chpass -oldstdinpass -newstdinpass <image>`
    static func changePassword(_ image: URL) -> [String] {
        ["chpass", "-oldstdinpass", "-newstdinpass", path(image)]
    }

    /// `compact <image> -stdinpass`
    static func compact(_ image: URL) -> [String] {
        ["compact", path(image), "-stdinpass"]
    }

    /// `info -plist`
    static func info() -> [String] {
        ["info", "-plist"]
    }

    // MARK: Values

    /// Size in kibibytes, rounded up. (`b` would mean 512-byte sectors in hdiutil, not bytes.)
    static func sizeSpecifier(bytes: Int64) -> String {
        let kibibytes = max(1, bytes / 1024 + (bytes % 1024 == 0 ? 0 : 1))
        return "\(kibibytes)k"
    }

    static func imageType(_ format: WritableImageFormat) -> String {
        switch format {
        case .sparseImage: "SPARSE"
        case .sparseBundle: "SPARSEBUNDLE"
        }
    }

    static func imageFormat(_ format: FinalImageFormat) -> String {
        switch format {
        case .compressed: "ULFO"
        case .readOnly: "UDRO"
        }
    }

    static func path(_ url: URL) -> String {
        url.path(percentEncoded: false)
    }
}
