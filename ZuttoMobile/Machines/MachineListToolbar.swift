//
//  MachineListToolbar.swift
//  Zutto
//

import SwiftUI

/// The list's buttons: its menu at the top right, and another machine at the bottom right.
struct MachineListToolbar: ToolbarContent {
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            MachineListMenu(canSelect: canSelect, select: select, edit: edit)
        }

        ToolbarSpacer(.flexible, placement: .bottomBar)

        ToolbarItem(placement: .bottomBar) {
            Button("Add a Machine", systemImage: "plus") { add() }
        }
    }
}
