//
//  NewFolderAlert.swift
//  Zutto
//

import SwiftUI

/// The question that asks a new folder's name, with a field for it: Create makes the
/// folder, an empty name "New Folder"; Cancel and Escape make nothing. The name typed
/// is the alert's own until it is sent.
struct NewFolderAlert: ViewModifier {
    @Bindable var store: WorkspacesStore

    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .alert("New Folder", isPresented: $store.isAskingForFolderName, presenting: store.newFolderPrompt) { prompt in
                TextField("Name", text: $name, prompt: Text("New Folder"))

                Button("Create") {
                    store.send(.newFolderNamed(name, for: prompt))
                }
                .keyboardShortcut(.defaultAction)

                Button("Cancel", role: .cancel) {
                    store.send(.newFolderCancelled)
                }
            } message: { _ in
                Text("Give the folder a name.")
            }
            .onChange(of: store.isAskingForFolderName) {
                name = ""
            }
    }
}

extension View {
    /// Asks the name of a new folder while the window's state has the question.
    func newFolderAlert(store: WorkspacesStore) -> some View {
        modifier(NewFolderAlert(store: store))
    }
}

#Preview {
    Text("Sidebar")
        .frame(width: 300, height: 200)
        .newFolderAlert(store: .preview())
}
