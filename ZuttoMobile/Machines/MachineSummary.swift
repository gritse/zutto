//
//  MachineSummary.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a collapsed machine still says.
struct MachineSummary: View {
    let machine: Machine

    var body: some View {
        if machine.standing != .connected {
            MachineRowSymbol(look: ConnectionNotice(machine.standing).look)
        } else if let signal = machine.workspaces?.compactMap(\.signal).max() {
            SignalSymbol(signal: signal)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    HStack {
        ForEach(store.machines) { machine in
            MachineSummary(machine: machine)
        }
    }
}
