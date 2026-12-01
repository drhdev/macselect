import MacselectUI

/// Wires the real adapters into the service container. Until work package C1 lands, the app runs on the
/// in-memory preview services and touches nothing on the system.
enum CompositionRoot {
    static func makeServices() -> ServiceContainer {
        .preview
    }
}
