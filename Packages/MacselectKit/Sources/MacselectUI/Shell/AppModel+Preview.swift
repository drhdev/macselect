import MacselectTestSupport

extension AppModel {
    /// An app model on preview services with the sample collections already loaded.
    public static var preview: AppModel {
        let model = AppModel(services: .preview)
        model.replaceCollections(SampleCollections.all)
        model.selectedCollectionID = model.collections.first?.id
        return model
    }
}
