//
//  SidebarFolder.swift
//  Zutto
//

/// A folder as the sidebar shows it: what is in it, whether that is shown under it, and,
/// while it is collapsed, what its workspaces say together where a workspace's row says
/// it of its own tabs.
nonisolated struct SidebarFolder: Identifiable, Equatable, Sendable {
    let id: WorkspaceFolder.ID

    let name: String

    /// The workspaces and the folders in it, in their one order.
    let items: [SidebarItem]

    let isExpanded: Bool

    /// Whether it can be changed now, its catalog's agent answering: renamed, deleted,
    /// dragged, and given a workspace dropped on its row.
    var canChange = true

    /// Whether a workspace can be made in it now (New Workspace in Folder): its
    /// catalog may be asked for one.
    var takesNewWorkspaces = true

    /// Whether Move Up can be asked now: a workspace or a folder is above it where it is,
    /// and its catalog's agent answers.
    var canMoveUp = true

    /// Whether Move Down can be asked now: a workspace or a folder is below it where it
    /// is, and its catalog's agent answers.
    var canMoveDown = true

    /// All workspaces in it, those of the folders in it too, in the order they are listed.
    var everyWorkspace: [Workspace] {
        items.flatMap(\.everyWorkspace)
    }

    /// The most urgent signal of the workspaces in it, at any depth, a dot on its icon,
    /// while it is collapsed; `nil` while it is expanded, as each workspace shows its own
    /// then, or the collapsed folder it is in.
    var signal: TabSignal? {
        isExpanded ? nil : everyWorkspace.compactMap(\.signal).max()
    }

    /// How many tabs of the workspaces in it, at any depth, need the person, the sum of
    /// their counts, while it is collapsed; `nil` while it is expanded, and for none.
    var needsInputCount: Int? {
        let count = everyWorkspace.compactMap(\.needsInputCount).reduce(0, +)

        return isExpanded || count == 0 ? nil : count
    }
}
