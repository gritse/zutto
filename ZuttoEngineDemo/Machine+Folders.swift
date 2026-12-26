//
//  Machine+Folders.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

extension Machine {
    /// Every folder of the machine, folders in folders too, in the list's order.
    var folders: [WorkspaceFolder] {
        Self.folders(in: items ?? [])
    }

    private static func folders(in items: [ListItem]) -> [WorkspaceFolder] {
        items.flatMap { item -> [WorkspaceFolder] in
            // `ListItem` has two cases: both are listed.
            switch item {
            case .workspace: []
            case .folder(let folder): [folder] + folders(in: folder.items)
            }
        }
    }
}
