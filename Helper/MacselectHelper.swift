import Foundation
import MacselectHelperProtocol

/// Entry point of the privileged helper (LaunchDaemon). The XPC listener follows in work package C3.
@main
enum MacselectHelper {
    static func main() {
        exit(0)
    }
}
