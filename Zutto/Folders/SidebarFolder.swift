//
//  SidebarFolder.swift
//  Zutto
//

/// A folder as the sidebar shows it, in its group after the loose workspaces: its
/// workspaces, whether they are shown under it, and, while it is collapsed, what they
/// say together where a workspace's row says it of its own tabs.
nonisolated struct SidebarFolder: Identifiable, Equatable, Sendable {
    let id: WorkspaceFolder.ID

    let name: String

    /// The folder's workspaces, in their order.
    let workspaces: [Workspace]

    let isExpanded: Bool

    /// Whether it can be changed now, its catalog's agent answering: renamed, deleted,
    /// dragged among its group's folders (`moveDisabled`), and given a workspace dropped
    /// on its row.
    var canChange = true

    /// Whether a workspace can be made in it now (New Workspace in Folder): its
    /// catalog may be asked for one.
    var takesNewWorkspaces = true

    /// Whether Move Up can be asked now: a folder of its group is above it, and its
    /// catalog's agent answers.
    var canMoveUp = true

    /// Whether Move Down can be asked now: a folder of its group is below it, and its
    /// catalog's agent answers.
    var canMoveDown = true

    /// The most urgent signal of its workspaces, a dot on its icon, while it is
    /// collapsed; `nil` while it is expanded, as each workspace shows its own then.
    var signal: TabSignal? {
        isExpanded ? nil : workspaces.compactMap(\.signal).max()
    }

    /// How many of its workspaces' tabs need the person, the sum of their counts,
    /// while it is collapsed; `nil` while it is expanded, and for none.
    var needsInputCount: Int? {
        let count = workspaces.compactMap(\.needsInputCount).reduce(0, +)

        return isExpanded || count == 0 ? nil : count
    }
}
