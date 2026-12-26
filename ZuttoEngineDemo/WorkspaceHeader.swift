//
//  WorkspaceHeader.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The header of a workspace's section: its icon, its name behind the folders it is
/// in, and what its tabs say together. It leads to the workspace's page. It reads the
/// workspace's object, so a changed signal draws this header again and not the
/// section with the rows that are dragged.
struct WorkspaceHeader: View {
    let workspace: Workspace

    /// The folders the workspace is in, from the top level down.
    let folders: [WorkspaceFolder]

    var body: some View {
        NavigationLink(value: Route.workspace(workspace.id)) {
            Label {
                VStack(alignment: .leading) {
                    Text(title)

                    Text(summary)
                        .font(.footnote)
                }
            } icon: {
                // The icon is one of the Mac's picker's symbols, or none.
                Image(systemName: workspace.icon ?? (workspace.runsClaudeCode ? "sparkles" : "terminal"))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workspace " + workspace.label)
        }
    }

    /// What the workspace is called, behind the folders it is in.
    private var title: String {
        (folders.map(\.name) + [workspace.label]).joined(separator: " / ")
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
