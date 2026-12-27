//
//  FolderMenuItems.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be done with a folder, for the menu of its row. There is nothing while its
/// machine takes no changes, and a menu without items does not open.
struct FolderMenuItems: View {
    let folder: WorkspaceFolder
    let rename: () -> Void
    let ungroup: () -> Void

    var body: some View {
        if folder.takesChanges {
            Section {
                Button("Rename", systemImage: "pencil") { rename() }
            }

            Section {
                Button("Ungroup", systemImage: "folder.badge.minus", role: .destructive) { ungroup() }
            }
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    Menu("Folder") {
        if let folder = store.machines[0].items?.allFolders.first {
            FolderMenuItems(folder: folder, rename: {}, ungroup: {})
        }
    }
}
