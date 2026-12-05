//
//  NewWorkspaceOnItems.swift
//  Hangar
//

import SwiftUI

/// The items of a menu that makes a workspace on a machine: one for each machine the
/// person listed and has in use, by its name.
struct NewWorkspaceOnItems: View {
    let machines: [RemoteMachine]

    /// Called with the machine the person chose.
    let add: (RemoteMachine.ID) -> Void

    var body: some View {
        ForEach(machines) { machine in
            Button {
                add(machine.id)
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
