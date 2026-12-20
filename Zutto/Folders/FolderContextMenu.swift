//
//  FolderContextMenu.swift
//  Zutto
//

import SwiftUI

/// What a right-click on a folder's row offers: a workspace in it, renaming it in a
/// popover beside the row, and deleting it, which asks nothing as nothing ends. Each
/// is greyed out while it cannot be asked of the folder's catalog.
struct FolderContextMenu: View {
    let folder: SidebarFolder

    let rename: () -> Void

    /// Takes what the person chose for the folder.
    let send: (FolderAction) -> Void

    var body: some View {
        Button("New Workspace in Folder") {
            send(.newWorkspace)
        }
        .disabled(!folder.takesNewWorkspaces)

        Button("Rename…", action: rename)
            .disabled(!folder.canChange)

        Button("Delete Folder") {
            send(.delete)
        }
        .disabled(!folder.canChange)
    }
}

#Preview {
    Menu("Folder") {
        FolderContextMenu(folder: .sample(), rename: {}, send: { _ in })
    }
    .padding()
}
