//
//  SidebarFolderRows.swift
//  Zutto
//

import SwiftUI

/// The folders of one group in the sidebar, after its loose workspaces: each a
/// disclosure group, empty or not, collapsed or not, with its row as the label and
/// its workspaces' rows inside, keyed by the folder's id. A folder is never a plain
/// row in one state and a group in another, so that the list changes it in place.
///
/// A folder is dragged among the group's folders, while its agent answers, with the
/// list's own move (`onMove`), and dropped where the list's line is. Not with the
/// reorder container the workspaces' rows have: a disclosure group that is an item of
/// one turns the whole list flat, every folder a row with no chevron and no workspaces
/// (seen on macOS 27.2). The list offers a dragged folder no place among workspaces or
/// in another group. A new order of the folders makes no new list (`SidebarListID`).
struct SidebarFolderRows<Rows: View>: View {
    let folders: [SidebarFolder]

    /// Whether a folder shows its workspaces; writing it collapses or expands it.
    let isExpanded: (WorkspaceFolder.ID) -> Binding<Bool>

    /// Whether a folder's rename popover is up.
    let isRenaming: (WorkspaceFolder.ID) -> Binding<Bool>

    /// Takes what the person does to a folder.
    let send: (WorkspaceFolder.ID, FolderAction) -> Void

    /// Takes what was dropped at a place in the group.
    let move: ([SidebarRowID], SidebarPlace) -> Void

    /// Called each time a folder's row comes on screen.
    let rowAppeared: () -> Void

    /// The rows of a folder's workspaces.
    @ViewBuilder let rows: (SidebarFolder) -> Rows

    var body: some View {
        ForEach(folders) { folder in
            DisclosureGroup(isExpanded: isExpanded(folder.id)) {
                rows(folder)
            } label: {
                FolderRow(
                    folder: folder,
                    isRenaming: isRenaming(folder.id),
                    send: { send(folder.id, $0) },
                    drop: { move($0.map(SidebarRowID.workspace), SidebarPlace(in: folder.id)) }
                )
                .onAppear(perform: rowAppeared)
            }
            .moveDisabled(!folder.canChange)
        }
        .onMove { offsets, place in
            let drop = folders.drop(of: offsets, at: place)

            if let folder = drop.dragged.first {
                let section = SidebarSection.ID(machine: folder.machine.remoteName)

                move([.folder(folder)], SidebarPlace(section: section, before: drop.target.map(SidebarRowID.folder)))
            }
        }
    }
}

#Preview {
    @Previewable @State var isExpanded = true

    List {
        SidebarFolderRows(
            folders: [.sample(showing: [.needsInput], [])],
            isExpanded: { _ in $isExpanded },
            isRenaming: { _ in .constant(false) },
            send: { _, _ in },
            move: { _, _ in },
            rowAppeared: {}
        ) { folder in
            ForEach(folder.workspaces) { workspace in
                Text(workspace.title)
            }
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 160)
}
