//
//  MachineListMenu.swift
//  Zutto
//

import SwiftUI

/// What can be done with the list as a whole, and another machine for it.
struct MachineListMenu: View {
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void

    var body: some View {
        Menu("More", systemImage: "ellipsis") {
            Section {
                Button("Select", systemImage: "checkmark.circle") { select() }
                    .disabled(!canSelect)

                Button("Edit", systemImage: "pencil") { edit() }
            }

            Section {
                Button("Add Machine", systemImage: "plus") { add() }
            }
        }
    }
}

#Preview {
    MachineListMenu(canSelect: true, select: {}, edit: {}, add: {})
}
