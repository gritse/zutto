//
//  MachineTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine's icon and name, as its section's title. While it is being connected to, a
/// spinner is in the icon's place, and what is under way is said below the name.
struct MachineTitle: View {
    let machine: Machine

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if machine.waiting != nil {
                    ProgressView()
                } else {
                    Image(systemName: "desktopcomputer")
                        .font(.title3)
                        .foregroundStyle(Color.secondary)
                }
            }
            .frame(minWidth: 28)
            .accessibilityHidden(true)

            // The colours and not the styles: a header's own style is a grey one.
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: machine.name)
                    .font(.headline)
                    .foregroundStyle(Color.primary)

                if let waiting = machine.waiting {
                    Text(waiting)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    VStack {
        ForEach(store.machines) { machine in
            MachineTitle(machine: machine)
        }
    }
    .padding()
}
