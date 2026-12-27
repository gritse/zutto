//
//  CloseSelectedButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Closes the selected workspaces, with one question for all of them while anything
/// runs in any. It closes what the question was about and nothing that came since.
struct CloseSelectedButton: View {
    @Environment(ZuttoStore.self) private var store

    let workspaces: [Workspace]
    let finish: () -> Void

    @State private var questions: [ClosingQuestion] = []
    @State private var isAsking = false

    var body: some View {
        Button("Close", systemImage: "trash") { askToClose() }
            .disabled(workspaces.isEmpty)
            .confirmationDialog(
                title,
                isPresented: $isAsking,
                titleVisibility: .visible
            ) {
                Button("Close", role: .destructive) { close() }
            } message: {
                Text("This ends ^[\(questions.reduce(0) { $0 + $1.tabs.count }) tab](inflect: true) and everything that runs there.")
            }
    }

    /// Written out for one and for more: a dialog's title is shown as plain text, where
    /// the system does not inflect a word by its number.
    private var title: Text {
        questions.count == 1 ? Text("Close 1 workspace?") : Text("Close \(questions.count) workspaces?")
    }

    private func askToClose() {
        questions = workspaces.compactMap { store.closingQuestion(for: $0.id) }

        if questions.contains(where: \.needsAsking) {
            isAsking = true
        } else {
            close()
        }
    }

    private func close() {
        for question in questions {
            store.close(question)
        }

        finish()
    }
}

#Preview {
    let store = ZuttoStore.preview()

    CloseSelectedButton(workspaces: store.machines[0].workspaces ?? []) {}
        .environment(store)
}
