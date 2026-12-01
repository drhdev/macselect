import CoreGraphics

/// Spacing scale shared by all views. Use these values instead of literals.
public enum Spacing {
    public static let extraSmall: CGFloat = 4
    public static let small: CGFloat = 8
    public static let medium: CGFloat = 12
    public static let large: CGFloat = 16
    public static let extraLarge: CGFloat = 24

    /// Minimum width of the source and target panes in the editor split.
    public static let paneMinimumWidth: CGFloat = 280
    /// Width range of the sidebar.
    public static let sidebarWidth: ClosedRange<CGFloat> = 180...320
}
