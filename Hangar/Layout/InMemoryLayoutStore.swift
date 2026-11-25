//
//  InMemoryLayoutStore.swift
//  Hangar
//

/// Stands in for the file store in previews and tests: it keeps the layout in memory
/// and touches no file.
final class InMemoryLayoutStore: LayoutStoring {
    /// What `load` returns. Saving replaces it.
    var layout: SavedLayout?

    /// Set to make `load` and `save` fail.
    var error: LayoutError?

    /// How many times a layout was saved.
    private(set) var saveCount = 0

    init(layout: SavedLayout? = nil) {
        self.layout = layout
    }

    func load() throws(LayoutError) -> SavedLayout? {
        if let error {
            throw error
        }

        return layout
    }

    func save(_ layout: SavedLayout) throws(LayoutError) {
        if let error {
            throw error
        }

        self.layout = layout
        saveCount += 1
    }
}
