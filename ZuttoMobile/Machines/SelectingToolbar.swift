//
//  SelectingToolbar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The list's buttons while workspaces are selected, where Notes has them: all of them
/// or none at the top left, the way out at the top right, and closing the selected ones
/// at the bottom right, or at the left where the system has that corner.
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
            FinishModeButton { finish() }
        }
        .sharedBackgroundVisibility(.hidden)

        if !WindowCorner.isTaken {
            ToolbarSpacer(.flexible, placement: .bottomBar)
        }

        ToolbarItem(placement: .bottomBar) {
            CloseSelectedButton(workspaces: workspaces, finish: finish)
        }

        if WindowCorner.isTaken {
            ToolbarSpacer(.flexible, placement: .bottomBar)
        }
    }
}
