//
//  SidebarWorkspaceRows.swift
//  Zutto
//

import SwiftUI

/// The rows of the workspaces of one group in the sidebar, its loose ones or those of
/// one of its folders, which can be dragged into another order among themselves, and
/// among the other rows of their group: into a folder, out of one or from one to another.
struct SidebarWorkspaceRows: View {
    let workspaces: [Workspace]

    /// The rows they are, which a drag that ends among them names.
    let rows: SidebarRowsID

    /// What a workspace is called after while the person has not named it.
    let workspaceTitle: WorkspaceTitle

    /// The workspaces a tab dragged from the tab strip can be dropped on.
    let tabDropTargets: Set<Workspace.ID>

    /// The workspace whose rename popover is open.
    @Binding var renaming: Workspace.ID?

    /// The workspace whose icon popover is open.
    @Binding var choosingIcon: Workspace.ID?

    /// Called each time a row comes on screen.
    let rowAppeared: () -> Void

    /// Takes what the person does to one workspace.
    let send: (Workspace.ID, WorkspaceAction) -> Void

    var body: some View {
        ForEach(workspaces) { workspace in
            WorkspaceRow(
                workspace: workspace,
                workspaceTitle: workspaceTitle,
                takesTabs: tabDropTargets.contains(workspace.id),
                isRenaming: $renaming[is: workspace.id],
                isChoosingIcon: $choosingIcon[is: workspace.id]
            ) { action in
                send(workspace.id, action)
            }
            .onAppear(perform: rowAppeared)
            // A click in the sidebar leaves the keyboard with the terminal.
            .listRefusesKeyboard()
        }
        .reorderable(collectionID: rows)
    }
}

#Preview {
    @Previewable @State var renaming: Workspace.ID?
    @Previewable @State var choosingIcon: Workspace.ID?

    List {
        SidebarWorkspaceRows(
            workspaces: [.sample(id: 1, tabs: [1], selected: 1), .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")],
            rows: SidebarRowsID(section: .thisMac),
            workspaceTitle: .tab,
            tabDropTargets: [],
            renaming: $renaming,
            choosingIcon: $choosingIcon,
            rowAppeared: {},
            send: { _, _ in }
        )
    }
    .frame(width: 220, height: 200)
}
