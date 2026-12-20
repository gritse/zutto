//
//  WorkspaceContextMenu.swift
//  Zutto
//

import SwiftUI

/// What a right-click on a workspace's row offers: renaming it and changing its icon,
/// in popovers beside the row, moving it to a folder or out of one when it is a
/// catalog's, and closing it.
struct WorkspaceContextMenu: View {
    /// What it offers of folders, or `nil` for a workspace of no catalog.
    let folders: WorkspaceFolderMenu?

    let rename: () -> Void

    let changeIcon: () -> Void

    /// Takes what the person chose for the workspace.
    let send: (WorkspaceAction) -> Void

    var body: some View {
        Button("Rename…", action: rename)

        Button("Change Icon…", action: changeIcon)

        if let folders {
            WorkspaceFolderMenuItems(menu: folders, send: send)
        }

        Button("Close Workspace") {
            send(.closeRequested)
        }
    }
}

#Preview {
    Menu("Workspace") {
        WorkspaceContextMenu(
            folders: WorkspaceFolderMenu(folders: [.sample()], isInFolder: true, isEnabled: true),
            rename: {},
            changeIcon: {},
            send: { _ in }
        )
    }
    .padding()
}
