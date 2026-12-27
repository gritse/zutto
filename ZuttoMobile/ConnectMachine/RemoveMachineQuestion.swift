//
//  RemoveMachineQuestion.swift
//  Zutto
//

import SwiftUI

/// Asks before a machine goes from the list, wherever that was chosen.
struct RemoveMachineQuestion: ViewModifier {
    let name: String
    @Binding var isPresented: Bool
    let remove: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text("Remove “\(name)”?"), isPresented: $isPresented, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { remove() }
            } message: {
                Text("It goes from this iPhone only. What runs on the machine is not touched.")
            }
    }
}
