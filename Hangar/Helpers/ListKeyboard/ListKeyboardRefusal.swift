//
//  ListKeyboardRefusal.swift
//  Hangar
//

import SwiftUI

/// Hosts a `ListKeyboardRefusalView`. SwiftUI has no way to say that a list takes no
/// keyboard focus while its rows can still be clicked, selected and dragged.
struct ListKeyboardRefusal: NSViewRepresentable {
    func makeNSView(context: Context) -> ListKeyboardRefusalView {
        ListKeyboardRefusalView()
    }

    func updateNSView(_ view: ListKeyboardRefusalView, context: Context) {}
}

extension View {
    /// Keeps the list this view is a row or a header of from taking the keyboard when
    /// it is clicked. One row or header that has it is enough for the whole list, and
    /// a list whose rows can all go needs it on its headers too.
    func listRefusesKeyboard() -> some View {
        background(ListKeyboardRefusal())
    }
}
