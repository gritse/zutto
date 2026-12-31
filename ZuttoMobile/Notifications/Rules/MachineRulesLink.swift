//
//  MachineRulesLink.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// A machine with whether it goes by the rules as they are now, and the way to its log.
struct MachineRulesLink: View {
    let machine: NotifyingMachine

    var body: some View {
        NavigationLink {
            MachineLogPage(id: machine.id, name: machine.name)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: machine.name)

                Text(machine.rules.text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#endif
