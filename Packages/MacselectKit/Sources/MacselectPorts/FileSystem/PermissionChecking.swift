/// Checks privacy permissions without changing them. Implemented by A5.
public protocol PermissionChecking: Sendable {
    /// Heuristic: tries to read protected probe paths, read-only.
    func hasFullDiskAccess() async -> Bool
}
