//
//  WorkspaceView.swift
//  Hangar
//

import SwiftUI

/// The content of one workspace. A placeholder until tabs and terminals are added.
struct WorkspaceView: View {
    let workspace: Workspace

    var body: some View {
        Text(workspace.title)
            .font(.title)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(workspace.title)
    }
}

#Preview {
    WorkspaceView(workspace: Workspace(id: 1, title: "Workspace 1"))
        .frame(width: 500, height: 300)
}
