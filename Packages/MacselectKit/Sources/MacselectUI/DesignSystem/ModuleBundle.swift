import Foundation

extension LocalizedStringResource.BundleDescription {
    /// The bundle holding this module's `Localizable.xcstrings`. Pass it to every `LocalizedStringResource`
    /// and use `Text(_:bundle: .module)` for literals, otherwise the main bundle is searched.
    nonisolated static var macselectUI: Self { .atURL(Bundle.module.bundleURL) }
}
