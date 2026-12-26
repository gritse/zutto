//
//  Machine+Folders.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension Machine {
    /// Every folder of the machine, folders in folders too, in the list's order.
    var folders: [WorkspaceFolder] {
        placedFolders.map(\.folder)
    }

    /// Every folder of the machine in the list's order, each with the folders it
    /// is in, from the top level down.
    var placedFolders: [(folder: WorkspaceFolder, above: [WorkspaceFolder])] {
        Self.folders(in: items ?? [], below: [])
    }

    /// The folders each workspace is in, from the top level down: none for a
    /// workspace at the top level.
    var foldersAboveWorkspaces: [Workspace.ID: [WorkspaceFolder]] {
        var above: [Workspace.ID: [WorkspaceFolder]] = [:]

        for placed in placedFolders {
            for case .workspace(let workspace) in placed.folder.items {
                above[workspace.id] = placed.above + [placed.folder]
            }
        }

        return above
    }

    private static func folders(in items: [ListItem], below above: [WorkspaceFolder]) -> [(folder: WorkspaceFolder, above: [WorkspaceFolder])] {
        items.flatMap { item -> [(folder: WorkspaceFolder, above: [WorkspaceFolder])] in
            // `ListItem` has two cases: both are listed.
            switch item {
            case .workspace: []
            case .folder(let folder): [(folder, above)] + folders(in: folder.items, below: above + [folder])
            }
        }
    }
}
