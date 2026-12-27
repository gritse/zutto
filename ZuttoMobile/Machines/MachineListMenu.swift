//
//  MachineListMenu.swift
//  Zutto
//

import SwiftUI

/// What can be done with the list as a whole.
struct MachineListMenu: View {
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void

    var body: some View {
        Menu("More", systemImage: "ellipsis") {
            Button("Select", systemImage: "checkmark.circle") { select() }
                .disabled(!canSelect)

            Button("Edit", systemImage: "pencil") { edit() }
        }
    }
}

#Preview {
    MachineListMenu(canSelect: true, select: {}, edit: {})
}
