//
//  EditingToolbar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A new folder, and the way out of editing the list. Each change is made as it is
/// done, so there is nothing to save or to cancel.
struct EditingToolbar: ToolbarContent {
    let machines: [Machine]
    let makeFolder: (Machine) -> Void
    let finish: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            AddMenuChoice(title: "New Folder", symbol: "folder.badge.plus", machines: machines, make: makeFolder)
        }

        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            Button("Done", systemImage: "checkmark") { finish() }
                .buttonStyle(.glassProminent)
        }
    }
}
