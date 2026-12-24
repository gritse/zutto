//
//  MachineConnectingItems.swift
//  Zutto
//

import SwiftUI

/// What a menu offers for a machine that is in use: reaching its agent again, logging in to
/// it and switching it off. The menu of its header in the sidebar has them
/// (`MachineHeaderMenu`), and that of its row in the settings (`ListedMachineMenu`).
struct MachineConnectingItems: View {
    /// The machine's header, which knows why it cannot be logged in to.
    let section: SidebarSection

    let reconnect: () -> Void
    let logIn: () -> Void
    let disable: () -> Void

    var body: some View {
        Button("Reconnect", action: reconnect)

        Button("Log In…", action: logIn)
            .disabled(section.logInUnavailable != nil)

        if let reason = section.logInUnavailable {
            Text(reason)
        }

        Divider()

        Button("Disable", action: disable)
    }
}

#Preview {
    Menu("Playground") {
        MachineConnectingItems(section: SidebarSection(id: .machine("Playground")), reconnect: {}, logIn: {}, disable: {})
    }
    .padding()
}
