/// The extended attribute that marks disk images created by macselect (E21).
///
/// The run pipeline writes it on every finished image; retention and destinations only ever delete files
/// that carry it and match the collection's naming scheme.
public enum ImageMarker {
    /// Name of the extended attribute.
    public static let attributeName = "local.macselect.image"
}
