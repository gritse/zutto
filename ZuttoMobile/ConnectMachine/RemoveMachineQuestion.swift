//
//  RemoveMachineQuestion.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Asks before a machine goes from the list, wherever that was chosen.
struct RemoveMachineQuestion: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    let machine: Machine
    @Binding var isPresented: Bool
    let remove: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text("Remove “\(machine.name)”?"), isPresented: $isPresented, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { remove() }
            } message: {
                Text(ClosingText.ofMachine(hasUnsentMessage: store.messages.hasUnsent(on: machine.id), endsAtLogout: machine.endsAtLogout))
            }
    }
}
