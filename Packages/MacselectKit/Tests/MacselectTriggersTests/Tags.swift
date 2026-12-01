import Testing

extension Tag {
    /// Stage 2: touches the real system; only enabled via `scripts/test-env/run-system-tests.sh`.
    @Tag static var system: Self
}
