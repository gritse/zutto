//
//  NewCatalogTab.swift
//  Hangar
//

/// A new tab the person asked for in a workspace of a catalog. The tabs of a
/// workspace cannot make it alone: its session is asked of the agent, under an id the
/// window makes, which the window does (`WorkspacesState+CatalogAsking.swift`).
nonisolated struct NewCatalogTab: Equatable, Sendable {
    /// The directory its shell starts in, or `nil` for the home folder.
    let directory: String?
}
