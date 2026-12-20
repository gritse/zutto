//
//  SidebarRowsID.swift
//  Zutto
//

/// Which rows of the sidebar a dragged workspace is among: the loose workspaces of a
/// group, or those of one of its folders. A workspace moves among the rows it is of,
/// and a drop among other rows moves nothing.
nonisolated struct SidebarRowsID: Hashable, Sendable {
    /// The group, by its machine.
    let section: SidebarSection.ID

    /// The catalog's id of the folder, or `nil` for the loose workspaces.
    var folder: String?
}
