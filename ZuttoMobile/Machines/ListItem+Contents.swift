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

    /// Where something goes to stand right after a folder of these items, at any depth:
    /// the row it goes before, `nil` for the end, and the place that row is in.
    ///
    /// - Parameter place: The place these items are at.
    func place(after folder: WorkspaceFolder.ID, in place: ListPlace) -> (next: ListItem.ID?, place: ListPlace)? {
        if let index = firstIndex(where: { $0.id == .folder(folder) }) {
            return (dropFirst(index + 1).first?.id, place)
        }

        for case .folder(let inner) in self {
            if let found = inner.items.place(after: folder, in: .folder(inner.id)) {
                return found
            }
        }

        return nil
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
