//
//  WorkspaceRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A workspace and its tabs: what it is called, its icon, what its tabs say together,
/// and a row for each tab. It reads the workspace's object.
struct WorkspaceRows: View {
    let workspace: Workspace

    var body: some View {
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

        ForEach(workspace.tabs) { tab in
            TabLink(tab: tab)
        }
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
