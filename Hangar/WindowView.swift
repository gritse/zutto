//
//  WindowView.swift
//  Hangar
//

import SwiftUI

/// The content of one window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @State private var store = WorkspacesStore()

    var body: some View {
        NavigationSplitView {
            WorkspaceSidebar(store: store)
        } detail: {
            if let workspace = store.state.selectedWorkspace {
                WorkspaceView(workspace: workspace)
            } else {
                ContentUnavailableView("No Workspace Selected", systemImage: "sidebar.left")
            }
        }
    }
}

#Preview {
    WindowView()
        .frame(width: 800, height: 400)
}
