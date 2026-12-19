//
//  TabStripMergeTarget.swift
//  Zutto
//

/// Another entry of the strip that an entry can be merged with, as its menu's
/// Merge with ▸ lists it: the entry's id and what it is called.
nonisolated struct TabStripMergeTarget: Identifiable, Equatable, Sendable {
    /// The entry's earliest tab.
    let id: WorkspaceTab.ID

    let label: String
}
