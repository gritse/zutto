//
//  RenameButton.swift
//  ZuttoEngineDemo
//

import SwiftUI

/// A button that asks for a name in the system's alert and hands on what was typed,
/// as it was typed: an empty name gives the automatic one back.
struct RenameButton: View {
    /// The name the thing has, which the field begins with.
    let name: String?
    let rename: (String) -> Void

    @State private var isAsking = false
    @State private var typed = ""

    var body: some View {
        Button("Rename…") {
            typed = name ?? ""
            isAsking = true
        }
        .alert("Rename", isPresented: $isAsking) {
            TextField("Name", text: $typed)
                .accessibilityIdentifier("new name")

            Button("Rename") {
                rename(typed)
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text("An empty name gives the automatic one back.")
        }
    }
}
