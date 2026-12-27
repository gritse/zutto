//
//  EditingToolbar.swift
//  Zutto
//

import SwiftUI

/// The way out of editing the list. Each change is made as it is done, so there is
/// nothing to save or to cancel.
struct EditingToolbar: ToolbarContent {
    let finish: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Done", systemImage: "checkmark") { finish() }
                .buttonStyle(.glassProminent)
        }
    }
}
