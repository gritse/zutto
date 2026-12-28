//
//  MachineListMenu.swift
//  Zutto
//

import SwiftUI

/// What can be done with the list as a whole, another machine for it, and what this app is.
struct MachineListMenu: View {
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void
    let about: () -> Void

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

            Section {
                Button("About Zutto", systemImage: "info.circle") { about() }
            }
        }
    }
}

#Preview {
    MachineListMenu(canSelect: true, select: {}, edit: {}, add: {}, about: {})
}
