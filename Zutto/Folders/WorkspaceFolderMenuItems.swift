//
//  WorkspaceFolderMenuItems.swift
//  Zutto
//

import SwiftUI

/// What a catalog's workspace's menu offers of folders: Move to Folder ▸ with the other
/// folders of its group and New Folder…, and Remove from Folder while it is in one.
/// Greyed out while its catalog's agent does not answer.
struct WorkspaceFolderMenuItems: View {
    let menu: WorkspaceFolderMenu

    /// Takes what the person chose for the workspace.
    let send: (WorkspaceAction) -> Void

    var body: some View {
        Group {
            Menu("Move to Folder") {
                ForEach(menu.folders) { folder in
                    Button(folder.name) {
                        send(.moveToFolder(folder.id.folder))
                    }
                }

                // Between the folders and New Folder…, and only then.
                if menu.hasOtherFolders {
                    Divider()
                }

                Button("New Folder…") {
                    send(.moveToNewFolderRequested)
                }
                .disabled(!menu.takesNewFolder)
            }

            if menu.isInFolder {
                Button("Remove from Folder") {
                    send(.removeFromFolder)
                }
            }
        }
        .disabled(!menu.isEnabled)
    }
}

#Preview {
    Menu("Workspace") {
        WorkspaceFolderMenuItems(menu: WorkspaceFolderMenu(folders: [.sample()], isInFolder: true, isEnabled: true), send: { _ in })
    }
    .padding()
}
