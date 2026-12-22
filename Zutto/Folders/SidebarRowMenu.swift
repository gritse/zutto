//
//  SidebarRowMenu.swift
//  Zutto
//

import SwiftUI

/// The menu of a row of the sidebar, or of the empty space beside the rows, where the
/// sidebar without groups offers the folder that a group's header does otherwise.
struct SidebarRowMenu: View {
    /// The row, or `nil` for the empty space.
    let row: SidebarRow?

    /// What each catalog's workspace offers of folders.
    let folderMenus: [Workspace.ID: WorkspaceFolderMenu]

    /// Opens a popover beside the row.
    let show: (SidebarPopover) -> Void

    let send: (WorkspacesAction) -> Void

    var body: some View {
        switch row {
        case .header(let section):
            MachineHeaderMenu(section: section) {
                send(.machine(section.id, $0))
            }

        case .item(.workspace(let workspace)):
            WorkspaceContextMenu(
                folders: folderMenus[workspace.id],
                rename: { show(.rename(.workspace(workspace.id))) },
                changeIcon: { show(.icon(.workspace(workspace.id))) },
                send: { send(.workspace(workspace.id, $0)) }
            )

        case .item(.folder(let folder)):
            FolderContextMenu(
                folder: folder,
                rename: { show(.rename(.folder(folder.id))) },
                send: { send(.folder(folder.id, $0)) }
            )

        case nil:
            Button("New Folder…") {
                send(.machine(.thisMac, .newFolderRequested))
            }
        }
    }
}

#Preview {
    Menu("Folder") {
        SidebarRowMenu(row: .item(.folder(.sample())), folderMenus: [:], show: { _ in }, send: { _ in })
    }
    .padding()
}
