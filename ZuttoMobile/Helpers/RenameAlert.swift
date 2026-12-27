//
//  RenameAlert.swift
//  Zutto
//

import SwiftUI

/// Asks for a name in the system's alert, beginning with the one there is.
struct RenameAlert: ViewModifier {
    let title: LocalizedStringResource
    let name: String
    let prompt: String
    let button: LocalizedStringResource
    @Binding var isPresented: Bool
    let rename: (String) -> Void

    @State private var typed = ""

    func body(content: Content) -> some View {
        content
            .alert(Text(title), isPresented: $isPresented) {
                TextField(text: $typed, prompt: Text(verbatim: prompt)) {
                    Text("Name")
                }

                Button("Cancel", role: .cancel) {}
                Button(button) { rename(typed) }
            }
            .onChange(of: isPresented) {
                if isPresented {
                    typed = name
                }
            }
            .holdsFailures(while: isPresented)
    }
}

extension View {
    func renameAlert(
        title: LocalizedStringResource,
        name: String,
        prompt: String,
        button: LocalizedStringResource = "Rename",
        isPresented: Binding<Bool>,
        rename: @escaping (String) -> Void
    ) -> some View {
        modifier(RenameAlert(title: title, name: name, prompt: prompt, button: button, isPresented: isPresented, rename: rename))
    }
}
