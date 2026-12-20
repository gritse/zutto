//
//  NewFolderSheet.swift
//  Zutto
//

import SwiftUI

/// The question for a new folder's name: a field that has the keyboard as it comes
/// up, Create (Return), which makes the folder, an empty name "New Folder", and
/// Cancel (Escape), which makes nothing. The name typed is the sheet's own until it
/// is sent.
struct NewFolderSheet: View {
    /// Takes the name the person typed, as they chose Create.
    let create: (String) -> Void

    let cancel: () -> Void

    @State private var name = ""

    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Folder")
                .font(.headline)

            TextField("Name", text: $name, prompt: Text("New Folder"))
                .focused($isTyping)
                .onSubmit { create(name) }

            HStack {
                Spacer()

                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)

                Button("Create") { create(name) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 300)
        .onAppear { isTyping = true }
    }
}

#Preview {
    NewFolderSheet(create: { _ in }, cancel: {})
}
