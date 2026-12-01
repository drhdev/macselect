import Testing

extension Tag {
    /// Stage-2 tests that need the real system; disabled unless `SystemTests.isEnabled`.
    @Tag static var system: Self
}
