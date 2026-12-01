import Testing

extension Tag {
    /// Stage-2 tests that touch the real system; enabled only by `scripts/test-env/run-system-tests.sh`.
    @Tag static var system: Self
}
