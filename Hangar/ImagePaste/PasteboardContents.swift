//
//  PasteboardContents.swift
//  Hangar
//

/// What a paste finds on the pasteboard, as much as deciding whether it sends an
/// image needs (`ImagePasteTrigger`).
nonisolated struct PasteboardContents: Equatable, Sendable {
    /// For each item, the absolute path of its file, or `nil` for an item that holds none.
    var files: [String?] = []

    /// Whether an item holds a picture: PNG or TIFF data, as a screenshot copied to
    /// the clipboard brings.
    var hasPicture = false

    /// Whether an item holds text. A file copied in Finder brings its name as text.
    var hasText = false
}
