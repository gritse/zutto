//
//  MachineListToolbar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The list's buttons: its menu at the top right, its filter at the bottom left, and what can
/// be added at the bottom right.
struct MachineListToolbar: ToolbarContent {
    let machines: [Machine]
    @Binding var isFiltered: Bool
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void
    let makeWorkspace: (Machine) -> Void
    let makeFolder: (Machine) -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            MachineListMenu(canSelect: canSelect, select: select, edit: edit, add: add)
        }

        ToolbarItem(placement: .bottomBar) {
            NewsFilterButton(isOn: $isFiltered)
        }

        ToolbarSpacer(.flexible, placement: .bottomBar)

        ToolbarItem(placement: .bottomBar) {
            AddMenu(machines: machines, makeWorkspace: makeWorkspace, makeFolder: makeFolder)
        }
    }
}
