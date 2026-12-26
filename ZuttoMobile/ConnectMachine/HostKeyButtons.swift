//
//  HostKeyButtons.swift
//  Zutto
//

import SwiftUI

/// The two answers: it is the machine, or back to the form, where the host may be what
/// is wrong.
struct HostKeyButtons: View {
    let trust: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button("Trust and Log In") { trust() }
                .buttonStyle(.glassProminent)

            Button("Cancel") { cancel() }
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
    HostKeyButtons(trust: {}, cancel: {})
}
