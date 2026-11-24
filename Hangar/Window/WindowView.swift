//
//  WindowView.swift
//  Hangar
//

import SwiftUI

/// The content of one window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @State private var store: WorkspacesStore

    /// The app's list of open windows, which this window joins while it is on screen.
    private let openWindows: OpenWindows?

    @Environment(\.colorScheme) private var colorScheme

    init(store: WorkspacesStore = WorkspacesStore(), openWindows: OpenWindows? = nil) {
        self.store = store
        self.openWindows = openWindows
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
        } windowChanged: { window in
            store.closeWindow = { [weak window] in
                window?.close()
            }
        }
        .onAppear {
            openWindows?.add(store)

            // The settings come first, so the first terminal starts with them.
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
            store.send(.windowAppeared)
        }
        .onChange(of: colorScheme) { _, colorScheme in
            store.send(.appearanceChanged(isDark: colorScheme == .dark))
        }
        .onDisappear {
            openWindows?.remove(store)
            store.send(.windowClosed)
        }
    }
}

#Preview {
    WindowView(store: .preview())
        .frame(width: 800, height: 400)
}
