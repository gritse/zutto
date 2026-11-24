//
//  WorkspaceTab.swift
//  Hangar
//

/// One tab in a workspace's tab strip.
nonisolated struct WorkspaceTab: Identifiable, Equatable, Sendable {
    /// Unique across the window: the owning workspace plus a number that workspace never reuses.
    nonisolated struct ID: Hashable, Sendable {
        let workspace: Workspace.ID
        let number: Int
    }

    let id: ID

    /// The title its terminal reported, once it has reported one.
    var title: String?
}
