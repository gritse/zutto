//
//  AddMachineButton.swift
//  Zutto
//

import SwiftUI

/// The welcome screen's first button, as wide as the screen's text.
struct AddMachineButton: View {
    let add: () -> Void

    var body: some View {
        Button("Add a Machine") { add() }
            .font(.headline)
            .buttonStyle(.glassProminent)
            .buttonSizing(.flexible)
            .controlSize(.extraLarge)
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
    }
}

#Preview {
    AddMachineButton {}
}
