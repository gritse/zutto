//
//  MachineRow.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A machine in the list: its name, where it is, and where the app stands with it.
struct MachineRow: View {
    let machine: Machine

    var body: some View {
        VStack(alignment: .leading) {
            Text(machine.name)

            Text("\(machine.user)@\(machine.host), port \(machine.port.formatted(.number.grouping(.never)))")
                .font(.footnote)
                .foregroundStyle(.secondary)

            StandingLabel(standing: machine.standing)
                .font(.footnote)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("machine " + machine.name)
    }
}
