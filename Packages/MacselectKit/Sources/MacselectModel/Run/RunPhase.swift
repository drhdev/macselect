/// Phases of a run (concept §7.3, §12.2), shown in the progress view.
public enum RunPhase: String, Hashable, Sendable, Codable, CaseIterable {
    case resolving
    case preflight
    case creatingImage
    case mounting
    case copying
    case synchronizing
    case writingManifest
    case unmounting
    case converting
    case verifying
    case transferring
    case applyingRetention
    case cleaningUp
    case finished
}
