//
//  ToolbarNewWorkspaceButton.swift
//  Hangar
//

import SwiftUI

/// The "+" in the window's toolbar, which adds a workspace. A click adds one on this
/// Mac. Once the person lists machines, the button also has a menu, behind its arrow
/// and a long press, that adds one on a machine.
struct ToolbarNewWorkspaceButton: View {
    /// The machines a workspace can be made on. With none, the button is a plain one.
    var machines: [RemoteMachine] = []

    /// Adds a workspace on this Mac.
    let add: () -> Void

    /// Adds a workspace on the machine of this name.
    var addOn: (RemoteMachine.ID) -> Void = { _ in }

    var body: some View {
        if machines.isEmpty {
            Button("New Workspace", systemImage: "plus", action: add)
        } else {
            Menu {
                Section("New Workspace On") {
                    NewWorkspaceOnItems(machines: machines, add: addOn)
                }
            } label: {
                Label("New Workspace", systemImage: "plus")
            } primaryAction: {
                add()
            }
        }
    }
}

#Preview("No machines") {
    ToolbarNewWorkspaceButton(add: {})
        .padding()
}

#Preview("With machines") {
    ToolbarNewWorkspaceButton(machines: [.sample(name: "Playground")], add: {})
        .padding()
}
