//
//  NoMachinesView.swift
//  Zutto
//

import SwiftUI

/// What Home says while the app has no machine: what the app is for, and that this
/// build cannot add one yet. It has no button, as there is nothing to do here yet.
struct NoMachinesView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("No Machines")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text("Zutto shows the tabs that run on your Macs and Linux machines. This build cannot add a machine yet.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

#Preview {
    NoMachinesView()
}
