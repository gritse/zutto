//
//  MachineRow.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A machine in the list: its name, where it is, where the app stands with it, and
/// what its tabs say together once its list is known.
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

            if machine.items != nil {
                CountsLine(counts: machine.counts)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if machine.sameAs != nil {
                Text("The same machine as one listed before")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("machine " + machine.name)
    }
}
