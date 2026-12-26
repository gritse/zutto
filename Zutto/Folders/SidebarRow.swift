//
//  SidebarRow.swift
//  Zutto
//

/// One row of the sidebar: a group's header, or a workspace or a folder.
nonisolated enum SidebarRow: Identifiable, Equatable, Sendable {
    case header(SidebarSection)
    case item(SidebarItem)

    var id: SidebarRowID {
        switch self {
        case .header(let section): .section(section.id)
        case .item(let item): item.id
        }
    }

    /// Whether a right-click on it has a menu: not on a header that offers nothing now.
    var offersMenu: Bool {
        guard case .header(let section) = self else {
            return true
        }

        return section.takesNewWorkspaces || section.takesNewFolders || section.offersConnecting
    }

    /// Whether it has buttons while the pointer is on it (`SidebarRowActions`): not where
    /// nothing can be made now, and never a workspace's row.
    var offersActions: Bool {
        switch self {
        case .header(let section): section.takesNewWorkspaces || section.takesNewFolders
        case .item(.folder(let folder)): folder.takesNewWorkspaces
        case .item(.workspace): false
        }
    }
}
