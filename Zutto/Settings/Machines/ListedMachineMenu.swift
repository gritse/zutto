//
//  ListedMachineMenu.swift
//  Zutto
//

import SwiftUI

/// What a right-click on a machine's row offers: what the sidebar's header does
/// (`MachineHeaderMenu`), and the machine's details and taking it out of the list.
struct ListedMachineMenu: View {
    let listed: ListedMachine

    let send: (ListedMachineAction) -> Void

    var body: some View {
        if listed.machine.isEnabled {
            Button("Reconnect") {
                send(.reconnect)
            }

            Button("Log In…") {
                send(.logIn)
            }
            .disabled(listed.header.logInUnavailable != nil)

            if let reason = listed.header.logInUnavailable {
                Text(reason)
            }

            Divider()

            Button("Disable") {
                send(.setEnabled(false))
            }
        } else {
            Button("Enable") {
                send(.setEnabled(true))
            }
        }

        Divider()

        Button("Details…") {
            send(.showDetails)
        }

        Button("Remove…") {
            send(.remove)
        }
    }
}

#Preview {
    Menu("Playground") {
        ListedMachineMenu(listed: ListedMachine(machine: .sample(), header: SidebarSection(id: .machine("Playground"))), send: { _ in })
    }
    .padding()
}
