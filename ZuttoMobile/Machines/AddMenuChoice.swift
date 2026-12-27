//
//  AddMenuChoice.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// One thing to add: a menu asks on which machine, unless there is only one.
struct AddMenuChoice: View {
    let title: LocalizedStringResource
    let symbol: String
    let machines: [Machine]
    let make: (Machine) -> Void

    var body: some View {
        if machines.count == 1, let machine = machines.first {
            Button(title, systemImage: symbol) { make(machine) }
                .disabled(!machine.takesChanges)
        } else {
            Menu(title, systemImage: symbol) {
                ForEach(machines) { machine in
                    AddMenuMachine(machine: machine) { make(machine) }
                }
            }
        }
    }
}

#Preview {
    Menu("Add") {
        AddMenuChoice(title: "New Folder", symbol: "folder.badge.plus", machines: ZuttoStore.preview().machines) { _ in }
    }
}
