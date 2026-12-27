//
//  MachineTitle.swift
//  Zutto
//

import SwiftUI

/// A machine's icon and name, as its section's title.
struct MachineTitle: View {
    let name: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "desktopcomputer")
                .font(.title3)
                .foregroundStyle(Color.secondary)
                .frame(minWidth: 28)
                .accessibilityHidden(true)

            // The colour and not the style: a header's own style is a grey one.
            Text(verbatim: name)
                .font(.headline)
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    MachineTitle(name: "studio.local")
        .padding()
}
