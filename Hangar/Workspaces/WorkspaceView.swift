//
//  WorkspaceView.swift
//  Hangar
//

import SwiftUI

/// The content of one workspace: its tab strip and the terminal of the selected tab below it.
struct WorkspaceView: View {
    let workspace: Workspace

    /// The terminal of the selected tab, while its session is running.
    let terminal: HangarTerminalView?

    let config: Config
    let send: (TabsAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(
                tabs: workspace.tabs,
                selection: workspace.selectedTab,
                isNumbered: config.numbersTabs,
                keybindings: config.keybindings,
                send: send
            )

            if workspace.tabs.isEmpty {
                ContentUnavailableView {
                    Label("No Tabs", systemImage: "rectangle.dashed")
                } actions: {
                    Button("New Tab") {
                        send(.newTab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ShellView(terminal: terminal, config: config)
            }
        }
        .navigationTitle(workspace.displayName)
    }
}

#Preview("With tabs") {
    var workspace = Workspace(id: 1, title: "Workspace 1")

    tabsReduce(workspace: &workspace, config: Config(), action: .addTab)
    tabsReduce(workspace: &workspace, config: Config(), action: .addTab)

    return WorkspaceView(workspace: workspace, terminal: nil, config: Config(), send: { _ in })
        .frame(width: 500, height: 300)
}

#Preview("Empty") {
    WorkspaceView(workspace: Workspace(id: 1, title: "Workspace 1"), terminal: nil, config: Config(), send: { _ in })
        .frame(width: 500, height: 300)
}
