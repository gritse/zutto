//
//  InMemoryLayoutStore.swift
//  Hangar
//

/// Stands in for the file store in previews and tests: it keeps the layout in memory
/// and touches no file.
final class InMemoryLayoutStore: LayoutStoring {
    /// What `load` returns. Saving replaces it.
    var layout: SavedLayout?

    /// One thing the store was asked to do.
    enum Call: Equatable {
        case load
        case save(SavedLayout)
    }

    /// Set to make `load` and `save` fail.
    var error: LayoutError?

    /// Everything the store was asked to do, in order, whether it worked or failed.
    private(set) var calls: [Call] = []

    /// How many times the store was asked to save.
    var saveCount: Int {
        calls.count { $0 != .load }
    }

    init(layout: SavedLayout? = nil) {
        self.layout = layout
    }

    func load() throws(LayoutError) -> SavedLayout? {
        calls.append(.load)

        if let error {
            throw error
        }

        return layout
    }

    func save(_ layout: SavedLayout) throws(LayoutError) {
        calls.append(.save(layout))

        if let error {
            throw error
        }

        self.layout = layout
    }
}
