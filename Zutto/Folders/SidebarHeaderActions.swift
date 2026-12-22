//
//  SidebarHeaderActions.swift
//  Zutto
//

import SwiftUI

/// The buttons on a group's header, which show while the pointer is on it: a folder and a
/// workspace in the group, as the header's menu offers them, and like it neither where the
/// group takes none.
struct SidebarHeaderActions: View {
    let row: SidebarRow

    let send: (WorkspacesAction) -> Void

    var body: some View {
        if case .header(let section) = row {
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
        }
    }
}

#Preview {
    HStack {
        SidebarHeaderActions(row: .header(SidebarSection(id: .thisMac, takesNewFolders: true)), send: { _ in })
    }
    .labelStyle(.iconOnly)
    .padding()
}
