//
//  MachineFormToolbar.swift
//  Zutto
//

import SwiftUI

/// The form's two buttons: away from it, and Add, which waits until everything that is
/// needed was typed. It is Save for a machine that is in the list.
struct MachineFormToolbar: ToolbarContent {
    let isSaved: Bool
    let canSave: Bool
    let cancel: () -> Void
    let save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", systemImage: "xmark", role: .cancel) { cancel() }
        }

        ToolbarItem(placement: .confirmationAction) {
            Button(isSaved ? "Save" : "Add") { save() }
                .disabled(!canSave)
        }
    }
}
