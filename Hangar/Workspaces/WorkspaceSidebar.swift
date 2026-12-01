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

    /// How many times a row has come on screen. The body reads it, so that the list is
    /// updated once more after each row appears, which a row's drop target needs: see
    /// `body` and `TabDropTargetModifier`.
    @State private var rowsShown = 0

    var body: some View {
        // For the rows' drop targets (`TabDropTargetModifier`), which rest on behaviour that
        // is not documented, observed with lldb on macOS 27.2: the list's table takes over
        // the drag for a row whose content has a drop destination, and registers the type
        // only on a list update after the row has rendered. Without such an update, a tab
        // dropped on a workspace right after launch, or right after the workspace was
        // added, does nothing until something else changes the list. Each row that appears
        // updates the list once. Doing it when the sidebar appears, or at once in a task,
        // is too early. Should a later SwiftUI change this, the drop itself stops working,
        // not only the highlight: re-run the manual cases T-39, T-58 and T-59 after every
        // macOS update.
        let _ = rowsShown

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
                .onAppear {
                    rowsShown += 1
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
