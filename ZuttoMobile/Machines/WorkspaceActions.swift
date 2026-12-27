//
//  WorkspaceActions.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a swipe on a workspace offers: closing it, which ends its tabs and asks first
/// while anything runs in them, and a name.
struct WorkspaceActions: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace

    @State private var closing: ClosingQuestion?
    @State private var isRenaming = false

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if workspace.takesChanges {
                    // No destructive role: the row would go before the question is answered.
                    Button("Close", systemImage: "xmark") { askToClose() }
                        .tint(.red)

                    Button("Rename", systemImage: "pencil") { isRenaming = true }
                        .tint(.blue)
                }
            }
            .confirmationDialog("Close “\(workspace.label)”?", item: $closing, titleVisibility: .visible) { question in
                Button("Close", role: .destructive) { store.close(question) }
            } message: { question in
                Text("This ends ^[\(question.tabs.count) tab](inflect: true) and everything that runs there.")
            }
            .renameAlert(title: "Rename Workspace", name: workspace.name ?? "", prompt: workspace.label, isPresented: $isRenaming) { name in
                store.rename(workspace.id, to: name)
            }
    }

    private func askToClose() {
        guard let question = store.closingQuestion(for: workspace.id) else {
            return
        }

        if question.needsAsking {
            closing = question
        } else {
            store.close(question)
        }
    }
}
