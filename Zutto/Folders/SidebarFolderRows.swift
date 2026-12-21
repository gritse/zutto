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
    let folders: [SidebarFolder]

    /// Whether a folder shows its workspaces; writing it collapses or expands it.
    let isExpanded: (WorkspaceFolder.ID) -> Binding<Bool>

    /// Whether a folder's rename popover is up.
    let isRenaming: (WorkspaceFolder.ID) -> Binding<Bool>

    /// Takes what the person does to a folder.
    let send: (WorkspaceFolder.ID, FolderAction) -> Void

    /// Called each time a folder's row comes on screen.
    let rowAppeared: () -> Void

    /// The rows of a folder's workspaces.
    @ViewBuilder let rows: (SidebarFolder) -> Rows

    var body: some View {
        ForEach(folders) { folder in
            DisclosureGroup(isExpanded: isExpanded(folder.id)) {
                rows(folder)
            } label: {
                FolderRow(folder: folder, isRenaming: isRenaming(folder.id)) { action in
                    send(folder.id, action)
                }
                .onAppear(perform: rowAppeared)
            }
        }
    }
}

#Preview {
    @Previewable @State var isExpanded = true

    List {
        SidebarFolderRows(folders: [.sample(showing: [.needsInput], [])], isExpanded: { _ in $isExpanded }, isRenaming: { _ in .constant(false) }, send: { _, _ in }, rowAppeared: {}) { folder in
            ForEach(folder.workspaces) { workspace in
                Text(workspace.title)
            }
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 160)
}
