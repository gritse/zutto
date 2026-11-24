//
//  Workspace.swift
//  Hangar
//

/// One entry in a window's sidebar, holding its own strip of tabs.
nonisolated struct Workspace: Identifiable, Equatable, Sendable {
    let id: Int

    /// The default title, "Workspace N".
    var title: String

    /// The name the person gave it, if they renamed it.
    var name: String?

    var tabs: [WorkspaceTab] = []

    var selectedTab: WorkspaceTab.ID?

    /// How many tabs this workspace has created so far. New tab ids are numbered from it.
    var createdTabCount = 0

    /// What the workspace is called on screen: the person's name, or else the default title.
    var displayName: String {
        name ?? title
    }
}
