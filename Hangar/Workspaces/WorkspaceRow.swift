//
//  WorkspaceRow.swift
//  Hangar
//

import SwiftUI

/// One workspace in the sidebar.
struct WorkspaceRow: View {
    let workspace: Workspace

    var body: some View {
        Label(workspace.title, systemImage: "terminal")
    }
}

#Preview {
    WorkspaceRow(workspace: Workspace(id: 1, title: "Workspace 1"))
        .padding()
}
