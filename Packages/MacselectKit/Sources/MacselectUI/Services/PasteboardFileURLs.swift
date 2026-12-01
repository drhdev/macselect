import AppKit

/// Reads file and folder URLs from a pasteboard (Services menu, drag and drop). AppKit, because the
/// Services menu and dragging info only hand over an `NSPasteboard`.
enum PasteboardFileURLs {
    /// The file URLs on `pasteboard`, in their order; other content is ignored.
    static func read(from pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (objects ?? []).compactMap { ($0 as? URL)?.standardizedFileURL }
    }

    /// Whether `pasteboard` offers at least one file URL.
    static func containsFiles(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    }
}
