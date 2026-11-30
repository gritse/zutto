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
            ForEach(store.state.workspaces) { workspace in
                WorkspaceRow(
                    workspace: workspace,
                    name: store.state.displayName(of: workspace),
                    automaticName: store.state.automaticName(of: workspace),
                    truncatesAtStart: store.state.isCalledAfterPath(workspace),
                    isRenaming: $renaming[is: workspace.id],
                    isChoosingIcon: $choosingIcon[is: workspace.id],
                    chooseIcon: { store.send(.setWorkspaceIcon(workspace.id, $0)) },
                    chooseColor: { store.send(.setWorkspaceColor(workspace.id, $0)) },
                    resetIcon: { store.send(.resetWorkspaceIcon(workspace.id)) },
                    rename: { store.send(.renameWorkspace(workspace.id, $0)) },
                    renameEnded: { store.send(.focusTerminal) },
                    close: { store.send(.requestCloseWorkspace(workspace.id)) }
                )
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
                    store.send(.requestCloseWorkspace(id))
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
            if store.state.config.showsToolbar {
                ToolbarItem {
                    Button("New Workspace", systemImage: "plus") {
                        store.send(.addWorkspace)
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom, alignment: .leading) {
            if !store.state.config.showsToolbar {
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
