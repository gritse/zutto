//
//  SidebarRowActions.swift
//  Zutto
//

import SwiftUI

/// The buttons on a row of the sidebar, which show while the pointer is on it: on a group's
/// header a folder and a workspace in the group, on a folder a workspace in the folder, each
/// as the row's menu offers it, and like it not where none can be made now. A workspace's row
/// has none (`SidebarRow.offersActions`).
struct SidebarRowActions: View {
    let row: SidebarRow

    let send: (WorkspacesAction) -> Void

    var body: some View {
        switch row {
        case .header(let section):
            if section.takesNewFolders {
                Button("New Folder…", systemImage: "folder.badge.plus") {
                    send(.machine(section.id, .newFolderRequested))
                }
                .imageScale(.large)
            }

            if section.takesNewWorkspaces {
                Button("New Workspace", systemImage: "plus.circle") {
                    send(.machine(section.id, .newWorkspace))
                }
                .imageScale(.large)
            }

        case .item(.folder(let folder)):
            if folder.takesNewWorkspaces {
                Button("New Workspace in Folder", systemImage: "plus.circle") {
                    send(.folder(folder.id, .newWorkspace))
                }
                .imageScale(.large)
            }

        case .item(.workspace):
            EmptyView()
        }
    }
}

#Preview {
    HStack {
        SidebarRowActions(row: .header(SidebarSection(id: .thisMac, takesNewFolders: true)), send: { _ in })
        SidebarRowActions(row: .item(.folder(.sample())), send: { _ in })
    }
    .labelStyle(.iconOnly)
    .padding()
}
