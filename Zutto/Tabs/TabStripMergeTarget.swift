//
//  TabStripMergeTarget.swift
//  Zutto
//

/// An entry of the strip as the menus' Merge with ▸ lists it: its id, and what it is
/// called there, its position with its label.
nonisolated struct TabStripMergeTarget: Identifiable, Equatable, Sendable {
    /// The entry's earliest tab.
    let id: WorkspaceTab.ID

    let label: String
}
