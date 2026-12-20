//
//  NewFolderQuestion.swift
//  Zutto
//

import SwiftUI

/// Asks a new folder's name while the window's state has the question
/// (`NewFolderPrompt`), in a small sheet whose field has the keyboard: an alert's
/// field does not take it on macOS, so that what is typed went nowhere.
struct NewFolderQuestion: ViewModifier {
    @Bindable var store: WorkspacesStore

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $store.isAskingForFolderName) {
                if let prompt = store.newFolderPrompt {
                    NewFolderSheet(
                        create: { store.send(.newFolderNamed($0, for: prompt)) },
                        cancel: { store.send(.newFolderCancelled) }
                    )
                }
            }
    }
}

extension View {
    /// Asks the name of a new folder while the window's state has the question.
    func newFolderQuestion(store: WorkspacesStore) -> some View {
        modifier(NewFolderQuestion(store: store))
    }
}

#Preview {
    Text("Sidebar")
        .frame(width: 300, height: 200)
        .newFolderQuestion(store: .preview())
}
