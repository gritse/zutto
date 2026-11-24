//
//  Workspace.swift
//  Hangar
//

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    var title: String

    var tabs: [WorkspaceTab] = []

    var selectedTab: WorkspaceTab.ID?

    /// How many tabs this workspace has created so far. New tab ids are numbered from it.
    var createdTabCount = 0
}
