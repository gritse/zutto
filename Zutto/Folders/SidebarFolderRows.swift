//
//  SidebarFolderRows.swift
//  Zutto
//

import SwiftUI

/// The folders of one group in the sidebar, after its loose workspaces: each a
/// disclosure group, empty or not, collapsed or not, with its row as the label and
/// its workspaces' rows inside, keyed by the folder's id. A folder is never a plain
/// row in one state and a group in another, so that the list changes it in place.
struct SidebarFolderRows<Rows: View>: View {
    @Bindable var store: WorkspacesStore

    let folders: [SidebarFolder]

    /// The rows of a folder's workspaces.
    @ViewBuilder let rows: (SidebarFolder) -> Rows

    var body: some View {
        ForEach(folders) { folder in
            DisclosureGroup(isExpanded: $store[isFolderExpanded: folder.id]) {
                rows(folder)
            } label: {
                FolderRow(folder: folder) { action in
                    store.send(.folder(folder.id, action))
                }
            }
        }
    }
}

#Preview {
    List {
        SidebarFolderRows(
            store: .preview(),
            folders: [SidebarFolder(id: WorkspaceFolder.sample().id, name: "Infra", workspaces: [], isExpanded: true)]
        ) { folder in
            Text(folder.name)
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 120)
}
