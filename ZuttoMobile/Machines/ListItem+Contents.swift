//
//  ListItem+Contents.swift
//  Zutto
//

import ZuttoEngine

extension [ListItem] {
    /// The workspaces in these items, at any depth, in the list's order.
    var allWorkspaces: [Workspace] {
        flatMap { item in
            switch item {
            case .workspace(let workspace): [workspace]
            case .folder(let folder): folder.items.allWorkspaces
            }
        }
    }

    /// The folders in these items, at any depth, in the list's order.
    var allFolders: [WorkspaceFolder] {
        flatMap { item in
            switch item {
            case .workspace: [WorkspaceFolder]()
            case .folder(let folder): [folder] + folder.items.allFolders
            }
        }
    }

    /// Each folder in these items, at any depth, with the workspaces in it.
    var folderContents: [ListItem.ID: Set<ListItem.ID>] {
        reduce(into: [:]) { contents, item in
            guard case .folder(let folder) = item else {
                return
            }

            contents[item.id] = Set(folder.items.allWorkspaces.map { .workspace($0.id) })
            contents.merge(folder.items.folderContents) { one, _ in one }
        }
    }
}
