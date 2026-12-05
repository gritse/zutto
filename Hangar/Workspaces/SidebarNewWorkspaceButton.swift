//
//  SidebarNewWorkspaceButton.swift
//  Hangar
//

import SwiftUI

/// The "+" at the bottom of the sidebar, which adds a workspace while the window has no
/// toolbar to hold that button. A click adds one on this Mac. Once the person lists
/// machines, the button also has a menu, behind its arrow and a long press, that adds
/// one on a machine.
struct SidebarNewWorkspaceButton: View {
    /// The machines a workspace can be made on. With none, the button is a plain one.
    var machines: [RemoteMachine] = []

    /// Adds a workspace on this Mac.
    let add: () -> Void

    /// Adds a workspace on the machine of this name.
    var addOn: (RemoteMachine.ID) -> Void = { _ in }

    var body: some View {
        if machines.isEmpty {
            Button(action: add) {
                label
            }
            .buttonStyle(.borderless)
            .help("New Workspace")
        } else {
            Menu {
                Section("New Workspace On") {
                    NewWorkspaceOnItems(machines: machines, add: addOn)
                }
            } label: {
                label
            } primaryAction: {
                add()
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("New Workspace")
        }
    }

    // The padding is part of the label, so that all of it takes the click.
    private var label: some View {
        Label("New Workspace", systemImage: "plus")
            .labelStyle(.iconOnly)
            .padding(10)
            .contentShape(.rect)
    }
}

#Preview("No machines") {
    SidebarNewWorkspaceButton(add: {})
        .padding()
}

#Preview("With machines") {
    SidebarNewWorkspaceButton(machines: [.sample(name: "Playground"), .sample(name: "Attic", destination: "attic")], add: {})
        .padding()
}
