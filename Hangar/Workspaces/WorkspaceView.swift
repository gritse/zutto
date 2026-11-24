//
//  WorkspaceView.swift
//  Hangar
//

import SwiftUI

/// The content of one workspace: its tab strip and the selected tab below it.
/// The tab content is a placeholder until terminals are added.
struct WorkspaceView: View {
    let workspace: Workspace
    let send: (TabsAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(tabs: workspace.tabs, selection: workspace.selectedTab, send: send)

            ZStack {
                if let number = workspace.selectedTabNumber {
                    Text("\(workspace.title), Tab \(number)")
                        .font(.title)
                        .foregroundStyle(.secondary)
                } else {
                    ContentUnavailableView {
                        Label("No Tabs", systemImage: "rectangle.dashed")
                    } actions: {
                        Button("New Tab") {
                            send(.addTab)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(workspace.title)
    }
}

#Preview("With tabs") {
    var workspace = Workspace(id: 1, title: "Workspace 1")

    tabsReduce(workspace: &workspace, action: .addTab)
    tabsReduce(workspace: &workspace, action: .addTab)

    return WorkspaceView(workspace: workspace, send: { _ in })
        .frame(width: 500, height: 300)
}

#Preview("Empty") {
    WorkspaceView(workspace: Workspace(id: 1, title: "Workspace 1"), send: { _ in })
        .frame(width: 500, height: 300)
}
