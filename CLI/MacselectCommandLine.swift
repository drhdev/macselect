import Foundation
import MacselectModel

/// Entry point of the `macselect` command-line tool. Commands follow in work package C2.
@main
enum MacselectCommandLine {
    static func main() {
        let usage = "macselect – Befehle folgen (Arbeitspaket C2).\n"
        FileHandle.standardError.write(Data(usage.utf8))
        exit(64)  // EX_USAGE
    }
}
