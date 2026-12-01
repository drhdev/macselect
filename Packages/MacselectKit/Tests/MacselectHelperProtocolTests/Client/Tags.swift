import Testing

extension Tag {
    /// Stage-2 tests that touch the real system (here: the installed helper). Disabled unless
    /// `SystemTests.isEnabled`.
    @Tag static var system: Self
}
