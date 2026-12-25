//
//  ItemRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What is in a machine, or in a folder, which can have folders in it: each
/// workspace with its tabs, and each folder with what is in it.
struct ItemRows: View {
    let items: [ListItem]

    var body: some View {
        ForEach(items) { item in
            // `ListItem` has two cases: both are listed.
            switch item {
            case .folder(let folder):
                FolderRows(folder: folder)

            case .workspace(let workspace):
                WorkspaceRows(workspace: workspace)
            }
        }
    }
}
