//
//  EditingWorkspaceRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace while the list is edited: closing it always asks first, as the button is
/// one tap away from the row.
struct EditingWorkspaceRow: View {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace
    let canChange: Bool

    @State private var prompts = WorkspacePrompts()

    var body: some View {
        EditingControls(
            name: workspace.label,
            isShown: canChange,
            removeWords: "Close \(workspace.label)",
            remove: { prompts.closing = store.closingQuestion(for: workspace.id) },
            edit: { prompts.isEditing = true }
        ) {
            ListRowLabel(title: workspace.label, icon: ListRowIcon(of: workspace), signal: nil)
        }
        .modifier(WorkspaceQuestions(workspace: workspace, prompts: $prompts))
    }
}

#Preview {
    let store = ZuttoStore.preview()

    List(store.machines[0].workspaces ?? []) { workspace in
        EditingWorkspaceRow(workspace: workspace, canChange: true)
    }
    .environment(store)
}
