//
//  ToolbarNewWorkspaceButton.swift
//  Hangar
//

import SwiftUI

/// The "+" in the window's toolbar, which adds a workspace. A click adds one where the
/// selected workspace is. Once the person lists machines, the button also has a menu,
/// behind its arrow and a long press, that adds one on this Mac or on a machine; while
/// no workspace can be made where the selected one is, a click opens that menu, and
/// without machines the button is greyed out.
struct ToolbarNewWorkspaceButton: View {
    /// The machines a workspace can be made on. With none, the button is a plain one.
    var machines: [RemoteMachine] = []

    /// Whether a workspace can be made where the selected one is.
    var canAdd = true

    /// Adds a workspace where the selected one is.
    let add: () -> Void

    /// Adds a workspace on the machine of this group.
    var addOn: (SidebarSection.ID) -> Void = { _ in }

    var body: some View {
        if machines.isEmpty {
            Button("New Workspace", systemImage: "plus", action: add)
                .disabled(!canAdd)
        } else if canAdd {
            Menu {
                items
            } label: {
                Label("New Workspace", systemImage: "plus")
            } primaryAction: {
                add()
            }
        } else {
            Menu {
                items
            } label: {
                Label("New Workspace", systemImage: "plus")
            }
        }
    }

    private var items: some View {
        Section("New Workspace On") {
            NewWorkspaceOnItems(machines: machines, add: addOn)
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

#Preview("Nowhere to add one") {
    ToolbarNewWorkspaceButton(machines: [.sample(name: "Playground")], canAdd: false, add: {})
        .padding()
}
