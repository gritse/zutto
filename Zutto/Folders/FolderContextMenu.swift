//
//  FolderContextMenu.swift
//  Zutto
//

import SwiftUI

/// What a right-click on a folder's row offers: a workspace in it, renaming it in a
/// popover beside the row, moving it above the folder before it or below the one after
/// it, as a drag does, for VoiceOver and for those who don't drag, and deleting it,
/// which asks nothing as nothing ends. Each is greyed out while it cannot be asked of
/// the folder's catalog, and a move at the end it would go past. Its moves and Delete
/// Folder give the keyboard back to the terminal, also when VoiceOver opened the menu
/// (VO-Shift-M on the folder's name), its cursor going with it: VoiceOver's Move Up and
/// Move Down actions on the name keep it there (`FolderAccessibilityActions`).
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

        Divider()

        Button("Move Up") {
            send(.moveUp(.menu))
        }
        .disabled(!folder.canMoveUp)

        Button("Move Down") {
            send(.moveDown(.menu))
        }
        .disabled(!folder.canMoveDown)

        Divider()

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
