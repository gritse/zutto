//
//  NewWorkspaceOnItems.swift
//  Hangar
//

import SwiftUI

/// The items of a menu that makes a workspace on a machine: this Mac first, so that one
/// can be made there whatever is selected, then one for each machine the person listed
/// and has in use, by its name.
struct NewWorkspaceOnItems: View {
    let machines: [RemoteMachine]

    /// Called with the group of the machine the person chose.
    let add: (SidebarSection.ID) -> Void

    var body: some View {
        Button {
            add(.thisMac)
        } label: {
            Label("This Mac", systemImage: "desktopcomputer")
        }

        ForEach(machines) { machine in
            Button {
                add(.machine(machine.id))
            } label: {
                Label(machine.name, systemImage: "server.rack")
            }
        }
    }
}

#Preview {
    Menu("New Workspace On") {
        NewWorkspaceOnItems(machines: [.sample(name: "Playground"), .sample(name: "Attic", destination: "attic")], add: { _ in })
    }
    .padding()
}
