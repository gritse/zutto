//
//  ConnectMachineToolbar.swift
//  Zutto
//

import SwiftUI

/// The way out for a machine that is in the list. One that is only being tried is left
/// by the way back to its form, and the host key's screen has buttons of its own.
struct ConnectMachineToolbar: ToolbarContent {
    let isShown: Bool
    let finish: () -> Void

    var body: some ToolbarContent {
        if isShown {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { finish() }
            }
        }
    }
}
