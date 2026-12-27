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
                Button("Rename") { rename(typed) }
            }
            .onChange(of: isPresented) {
                if isPresented {
                    typed = name
                }
            }
    }
}

extension View {
    func renameAlert(
        title: LocalizedStringResource,
        name: String,
        prompt: String,
        isPresented: Binding<Bool>,
        rename: @escaping (String) -> Void
    ) -> some View {
        modifier(RenameAlert(title: title, name: name, prompt: prompt, isPresented: isPresented, rename: rename))
    }
}
