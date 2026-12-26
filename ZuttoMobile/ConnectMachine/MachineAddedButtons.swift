//
//  MachineAddedButtons.swift
//  Zutto
//

import SwiftUI

/// What follows once a machine was added.
struct MachineAddedButtons: View {
    let finish: () -> Void
    let addAnother: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button("Done") { finish() }
                .buttonStyle(.glassProminent)

            Button("Add Another") { addAnother() }
                .buttonStyle(.glass)
        }
        .font(.headline)
        .buttonSizing(.flexible)
        .controlSize(.extraLarge)
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }
}

#Preview {
    MachineAddedButtons(finish: {}, addAnother: {})
}
