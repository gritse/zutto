//
//  WorkspaceSidebar.swift
//  Hangar
//

import SwiftUI

/// The list of a window's workspaces, with a button to add one.
struct WorkspaceSidebar: View {
    @Bindable var store: WorkspacesStore

    /// The workspace whose rename popover is open.
    @State private var renaming: Workspace.ID?

    /// The workspace whose icon popover is open.
    @State private var choosingIcon: Workspace.ID?

    var body: some View {
        List(selection: $store.selection) {
            ForEach(store.workspaces) { workspace in
                WorkspaceRow(
                    workspace: workspace,
                    workspaceTitle: store.config.workspaceTitle,
                    takesTabs: store.tabDropTargets.contains(workspace.id),
                    isRenaming: $renaming[is: workspace.id],
                    isChoosingIcon: $choosingIcon[is: workspace.id]
                ) { action in
                    store.send(.workspace(workspace.id, action))
                }
            }
            .reorderableWhereAvailable()
        }
        .contextMenu(forSelectionType: Workspace.ID.self) { ids in
            if let id = ids.first {
                Button("Rename…") {
                    renaming = id
                }

                Button("Change Icon…") {
                    choosingIcon = id
                }

                Button("Close Workspace") {
                    store.send(.workspace(id, .closeRequested))
                }
            }
        } primaryAction: { ids in
            // A double-click on a row.
            renaming = ids.first
        }
        .reorderContainerWhereAvailable(for: Workspace.self) { ids, target in
            store.send(.moveWorkspaces(ids, before: target))
        }
        .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 320)
        // The button that adds a workspace is in the toolbar when the window has one, and
        // at the bottom of the sidebar when it has none, which keeps the title bar slim.
        .toolbar {
            if store.config.showsToolbar {
                ToolbarItem {
                    Button("New Workspace", systemImage: "plus") {
                        store.send(.addWorkspace)
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom, alignment: .leading) {
            if !store.config.showsToolbar {
                SidebarNewWorkspaceButton {
                    store.send(.addWorkspace)
                }
            }
        }
    }
}

#Preview {
    WorkspaceSidebar(store: .preview())
        .frame(width: 220, height: 300)
}
