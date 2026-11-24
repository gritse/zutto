//
//  WindowView.swift
//  Hangar
//

import SwiftUI

/// The content of one window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @State private var store = WorkspacesStore()

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationSplitView {
            WorkspaceSidebar(store: store)
        } detail: {
            if let workspace = store.state.selectedWorkspace {
                WorkspaceView(workspace: workspace) { action in
                    store.send(.tabs(action, in: workspace.id))
                }
            } else {
                ContentUnavailableView("No Workspace Selected", systemImage: "sidebar.left")
            }
        }
        .focusedSceneValue(\.workspacesStore, store)
        .onAppear {
            store.closeWindow = { dismiss() }
        }
    }
}

#Preview {
    WindowView()
        .frame(width: 800, height: 400)
}
