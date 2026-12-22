//
//  WorkspaceRow.swift
//  Zutto
//

import SidebarOutline
import SwiftUI

/// One workspace in the sidebar. A middle click on the row closes it. Its icon is the one
/// the person chose, or else says whether Claude Code runs in it, with the most urgent
/// signal among its tabs as a dot on the corner. The number of its tabs that need the
/// person is at the trailing edge, where Mail has its count of unread messages. Its menu,
/// its popovers and what is dropped on it are the outline's (`WorkspaceSidebarList`).
struct WorkspaceRow: View {
    let workspace: Workspace

    /// What the workspace is called after while the person has not named it: what its
    /// first tab shows, or the directory that tab's shell is in.
    var workspaceTitle = WorkspaceTitle.tab

    /// Takes what the person does to the workspace on the row: a request to close it.
    let send: (WorkspaceAction) -> Void

    var body: some View {
        Label {
            // A directory with its path loses its start where it does not fit, not its end.
            Text(workspace.displayName(following: workspaceTitle))
                .lineLimit(1)
                .truncationMode(workspace.isCalledAfterPath(following: workspaceTitle) ? .head : .tail)
        } icon: {
            WorkspaceIcon(kind: workspace.iconKind, color: workspace.color, signal: workspace.signal)
        }
        .sidebarRowStyle(count: workspace.needsInputCount)
        // Anywhere on the row's highlight, not only over what the row shows.
        .onRowMiddleClick {
            send(.closeRequested)
        }
    }
}

#Preview("Named") {
    WorkspaceRow(workspace: Workspace(id: 1, number: 1, name: "Build server"), send: { _ in })
        .padding()
        .frame(width: 220)
}

#Preview("Signals") {
    let workspaces = [
        Workspace.sample(id: 1, showing: [.working, .finished]),
        Workspace.sample(id: 2, showing: [.needsInput, .needsInput, .working]),
        Workspace.sample(id: 3, showing: [.finished, .idle]),
        Workspace.sample(id: 4, showing: [.failed]),
        Workspace.sample(id: 5, showing: [.idle]),
        Workspace.sample(id: 6, tabs: [1], selected: 1),
    ]

    SidebarOutline(workspaces.map { OutlineNode($0) }, selection: .constant(1), label: "Preview") { workspace in
        WorkspaceRow(workspace: workspace, send: { _ in })
    }
    .frame(width: 220, height: 280)
}
