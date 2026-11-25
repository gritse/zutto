//
//  WindowView.swift
//  Hangar
//

import SwiftUI

/// The content of the app's window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @Bindable private var store: WorkspacesStore

    @Environment(\.colorScheme) private var colorScheme

    init(store: WorkspacesStore) {
        self.store = store
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $store.isSidebarHidden.sidebarVisibility) {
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
        .modifier(
            CloseConfirmationAlert(
                isPresented: $store.isConfirmingClose,
                confirmation: store.state.closeConfirmation
            ) {
                store.send(.confirmClose)
            }
        )
        .onWindowCloseButton {
            store.send(.requestCloseWindow)
        }
        .onAppear {
            // The settings come first, so the first terminal starts with them.
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
            store.send(.windowAppeared)
        }
        .onChange(of: colorScheme) { _, colorScheme in
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
        }
    }
}

#Preview {
    WindowView(store: .preview())
        .frame(width: 800, height: 400)
}
