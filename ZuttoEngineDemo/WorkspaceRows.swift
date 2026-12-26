//
//  WorkspaceRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A workspace and its tabs: what it is called, its icon, what its tabs say together,
/// and a row for each tab. Its own row leads to its page; its tabs are dragged into
/// another order, and into another workspace, by whichever list they are in. It
/// reads the workspace's object.
struct WorkspaceRows: View {
    let workspace: Workspace

    var body: some View {
        NavigationLink(value: Route.workspace(workspace.id)) {
            Label {
                VStack(alignment: .leading) {
                    Text(workspace.label)

                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                // The icon is one of the Mac's picker's symbols, or none.
                Image(systemName: workspace.icon ?? (workspace.runsClaudeCode ? "sparkles" : "terminal"))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workspace " + workspace.label)
        }

        ForEach(workspace.tabs) { tab in
            TabLink(tab: tab)
        }
        .reorderable(collectionID: workspace.id)
    }

    private var summary: String {
        var parts = [workspace.signal?.words ?? "no signal"]

        if let color = workspace.color {
            parts.append(color.rawValue)
        }

        if let name = workspace.name {
            parts.append("named \(name)")
        }

        parts.append("\(workspace.counts.tabs) \(workspace.counts.tabs == 1 ? "tab" : "tabs")")

        return parts.joined(separator: ", ")
    }
}
