//
//  WorkspaceRow.swift
//  Hangar
//

import SwiftUI

/// One workspace in the sidebar. Renaming it happens in a popover next to the row.
struct WorkspaceRow: View {
    let workspace: Workspace

    @Binding var isRenaming: Bool

    let rename: (String) -> Void

    /// Called when the rename popover has gone away, however it ended.
    let renameEnded: () -> Void

    var body: some View {
        Label(workspace.displayName, systemImage: "terminal")
            .popover(isPresented: $isRenaming, arrowEdge: .trailing) {
                RenamePopover(text: workspace.displayName, placeholder: workspace.title, commit: rename)
                    .onDisappear(perform: renameEnded)
            }
    }
}

#Preview("Named") {
    WorkspaceRow(
        workspace: Workspace(id: 1, title: "Workspace 1", name: "Build server"),
        isRenaming: .constant(false),
        rename: { _ in },
        renameEnded: {}
    )
    .padding()
}

#Preview("Renaming") {
    WorkspaceRow(
        workspace: Workspace(id: 1, title: "Workspace 1"),
        isRenaming: .constant(true),
        rename: { _ in },
        renameEnded: {}
    )
    .padding()
    .frame(width: 220, height: 120, alignment: .top)
}
