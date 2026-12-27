//
//  SelectingToolbar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The list's buttons while workspaces are selected, where Notes has them: all of them
/// or none at the top left, the way out at the top right, and closing the selected ones
/// at the bottom right.
struct SelectingToolbar: ToolbarContent {
    let workspaces: [Workspace]
    let isAllSelected: Bool
    let toggleAll: () -> Void
    let finish: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(isAllSelected ? "Deselect All" : "Select All") { toggleAll() }
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button("Cancel", systemImage: "xmark") { finish() }
                .buttonStyle(.glassProminent)
        }

        ToolbarSpacer(.flexible, placement: .bottomBar)

        ToolbarItem(placement: .bottomBar) {
            CloseSelectedButton(workspaces: workspaces, finish: finish)
        }
    }
}
