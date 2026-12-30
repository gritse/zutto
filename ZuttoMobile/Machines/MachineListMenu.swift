//
//  MachineListMenu.swift
//  Zutto
//

import SwiftUI

/// What can be done with the list as a whole, another machine for it, what the machines
/// tell this phone, and what this app is.
struct MachineListMenu: View {
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void
    let notifications: () -> Void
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
                Button("Notifications", systemImage: "bell") { notifications() }

                Button("About Zutto", systemImage: "info.circle") { about() }
            }
        }
    }
}

#Preview {
    MachineListMenu(canSelect: true, select: {}, edit: {}, add: {}, notifications: {}, about: {})
}
