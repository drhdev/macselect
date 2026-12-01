import Foundation

/// The `NSXPCInterface` for `HelperXPCProtocol`, shared by app and helper so both allow the same classes.
public enum HelperXPCInterface {
    /// Builds the interface; the path arrays may contain only strings.
    public static func make() -> NSXPCInterface {
        let interface = NSXPCInterface(with: HelperXPCProtocol.self)
        let selector = #selector(HelperXPCProtocol.copyAllowlisted(sourcePaths:targetPaths:intoMountedImage:))
        // `NSSet<Class>` bridges only through a dynamic cast; it always succeeds for class objects.
        guard let pathClasses = NSSet(array: [NSArray.self, NSString.self]) as? Set<AnyHashable> else {
            return interface
        }
        interface.setClasses(pathClasses, for: selector, argumentIndex: 0, ofReply: false)
        interface.setClasses(pathClasses, for: selector, argumentIndex: 1, ofReply: false)
        return interface
    }
}
