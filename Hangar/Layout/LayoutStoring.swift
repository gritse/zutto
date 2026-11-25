//
//  LayoutStoring.swift
//  Hangar
//

/// Keeps the layout of workspaces and tabs between launches, wherever it is stored.
protocol LayoutStoring {
    /// The layout saved last, or `nil` when none has been saved yet.
    func load() throws(LayoutError) -> SavedLayout?

    /// Replaces what was saved with `layout`.
    func save(_ layout: SavedLayout) throws(LayoutError)
}
