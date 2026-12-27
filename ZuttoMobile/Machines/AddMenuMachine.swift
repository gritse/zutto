//
//  AddMenuMachine.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine to add something to. One that takes no changes now says why.
struct AddMenuMachine: View {
    let machine: Machine
    let choose: () -> Void

    var body: some View {
        Button { choose() } label: {
            Text(verbatim: machine.name)

            if !machine.takesChanges {
                Text(machine.waiting ?? "Not Connected")
            }

            Image(systemName: "desktopcomputer")
        }
        .disabled(!machine.takesChanges)
    }
}

#Preview {
    Menu("Machines") {
        ForEach(ZuttoStore.preview(.troubles).machines) { machine in
            AddMenuMachine(machine: machine) {}
        }
    }
}
