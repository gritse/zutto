//
//  WindowView.swift
//  Hangar
//

import SwiftUI

/// The content of one window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @State private var store: WorkspacesStore

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    init(store: WorkspacesStore = WorkspacesStore()) {
        self.store = store
    }

    var body: some View {
        NavigationSplitView {
            WorkspaceSidebar(store: store)
        } detail: {
            if let workspace = store.state.selectedWorkspace {
                WorkspaceView(
                    workspace: workspace,
                    terminal: store.selectedTerminal,
                    config: store.state.config
                ) { action in
                    store.send(.tabs(action, in: workspace.id))
                }
            } else {
                ContentUnavailableView("No Workspace Selected", systemImage: "sidebar.left")
            }
        }
        .focusedSceneValue(\.workspacesStore, store)
        .onAppear {
            store.closeWindow = { dismiss() }

            // The settings come first, so the first terminal starts with them.
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
            store.send(.windowAppeared)
        }
        .onChange(of: colorScheme) { _, colorScheme in
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
        }
        .onDisappear {
            store.send(.windowClosed)
        }
    }
}

#Preview {
    WindowView(store: .preview())
        .frame(width: 800, height: 400)
}
