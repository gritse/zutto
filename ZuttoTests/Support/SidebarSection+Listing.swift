//
//  SidebarSection+Listing.swift
//  ZuttoTests
//

@testable import Zutto

// What a group of the sidebar has, by kind.

extension SidebarSection {
    /// The workspaces in no folder.
    var workspaces: [Workspace] {
        items.workspaces
    }

    /// Every folder, one in another right after it.
    var folders: [SidebarFolder] {
        items.everyFolder
    }
}

extension SidebarFolder {
    /// The workspaces right in the folder.
    var workspaces: [Workspace] {
        items.workspaces
    }
}

private extension [SidebarItem] {
    var workspaces: [Workspace] {
        compactMap { if case .workspace(let workspace) = $0 { workspace } else { nil } }
    }

    var everyFolder: [SidebarFolder] {
        flatMap { item -> [SidebarFolder] in
            guard case .folder(let folder) = item else {
                return []
            }

            return [folder] + folder.items.everyFolder
        }
    }
}
