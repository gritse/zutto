//
//  MachineListToolbar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The list's buttons: its menu at the top right, its filter at the bottom left, and what can
/// be added at the bottom right, or beside the filter where the system has that corner.
struct MachineListToolbar: ToolbarContent {
    let machines: [Machine]
    @Binding var filter: NewsFilter
    let canSelect: Bool
    let select: () -> Void
    let edit: () -> Void
    let add: () -> Void
    let notifications: () -> Void
    let about: () -> Void
    let makeWorkspace: (Machine) -> Void
    let makeFolder: (Machine) -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            MachineListMenu(canSelect: canSelect, select: select, edit: edit, add: add, notifications: notifications, about: about)
        }

        ToolbarItem(placement: .bottomBar) {
            NewsFilterButton(filter: $filter)
        }

        ToolbarSpacer(WindowCorner.isTaken ? .fixed : .flexible, placement: .bottomBar)

        ToolbarItem(placement: .bottomBar) {
            // The filtered list has tabs alone.
            AddMenu(machines: machines, add: add, makeWorkspace: makeWorkspace, makeFolder: filter.isOn ? nil : makeFolder)
        }

        if WindowCorner.isTaken {
            ToolbarSpacer(.flexible, placement: .bottomBar)
        }
    }
}
