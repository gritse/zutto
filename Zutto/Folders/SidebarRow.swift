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
}
