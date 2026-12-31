//
//  TabSurface.swift
//  ZuttoEngine
//

/// A surface that is in sight, and the tab it shows. Whoever makes surfaces numbers
/// them, each number once in a run.
nonisolated struct TabSurface: Equatable, Sendable {
    let id: Int
    var tab: WorkspaceTab.ID

    /// Whether its screen has something of its own over it, or draws it not at all, as behind
    /// the cards of the tabs: the tab stays open, and nobody looks at it.
    var isHidden = false
}
