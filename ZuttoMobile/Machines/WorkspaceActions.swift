//
//  WorkspaceActions.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a swipe on a workspace offers, a name and closing it, and what its row asks.
struct WorkspaceActions: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace
    @Binding var prompts: WorkspacePrompts

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if workspace.takesChanges {
                    // No destructive role: the row would go before the question is answered.
                    Button("Close", systemImage: "xmark") { prompts.close(workspace, in: store) }
                        .tint(.red)

                    Button("Rename", systemImage: "pencil") { prompts.isRenaming = true }
                        .tint(.blue)
                }
            }
            .modifier(WorkspaceQuestions(workspace: workspace, prompts: $prompts))
    }
}
