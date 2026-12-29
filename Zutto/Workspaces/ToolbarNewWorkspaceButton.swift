//
//  ToolbarNewWorkspaceButton.swift
//  Zutto
//

import SwiftUI

/// The "+" in the window's toolbar, which adds a workspace. A click adds one where the
/// selected workspace is. Its menu, behind its arrow and a long press, adds one on this
/// Mac or on a machine, once the person lists machines, and in a directory they worked in
/// lately or choose. While no workspace can be made where the selected one is, a click
/// opens that menu, and without machines, when there is no other place, the button is
/// greyed out.
struct ToolbarNewWorkspaceButton: View {
    /// The machines a workspace can be made on.
    var machines: [RemoteMachine] = []

    /// The recent directories the menu shows.
    var recents: [RecentDirectoryItem] = []

    /// Whether a workspace can be made where the selected one is.
    var canAdd = true

    /// Whether the person can be asked for a directory on this Mac.
    var canChooseDirectory = true

    /// Whether the arrow beside the "+" shows. Without it, the menu opens while the "+" is held.
    var showsArrow = true

    let send: (NewWorkspaceChoice) -> Void

    /// What the menu shows. SwiftUI keeps the menu of a button in a toolbar as it was
    /// when it first opened, so a button whose menu changed is another one.
    private struct Contents: Hashable {
        var machines: [RemoteMachine.ID]
        var recents: [RecentDirectoryItem]
        var canChooseDirectory: Bool
    }

    var body: some View {
        button
            .menuIndicator(showsArrow ? .visible : .hidden)
            .id(Contents(machines: machines.map(\.id), recents: recents, canChooseDirectory: canChooseDirectory))
    }

    @ViewBuilder private var button: some View {
        if canAdd {
            Menu {
                items
            } label: {
                Label("New Workspace", systemImage: "plus")
            } primaryAction: {
                send(.whereSelected)
            }
        } else {
            Menu {
                items
            } label: {
                Label("New Workspace", systemImage: "plus")
            }
            .disabled(machines.isEmpty)
        }
    }

    @ViewBuilder private var items: some View {
        if !machines.isEmpty {
            Section("New Workspace On") {
                NewWorkspaceOnItems(machines: machines) { send(.on($0)) }
            }
        }

        if !recents.isEmpty {
            Section("Recent Directories") {
                RecentDirectoryItems(items: recents) { send(.inRecent($0)) }
            }
        }

        Section {
            ChooseDirectoryButton(isEnabled: canChooseDirectory) { send(.inOther) }
        }
    }
}

#Preview("No machines") {
    ToolbarNewWorkspaceButton { _ in }
        .padding()
}

#Preview("With machines and directories") {
    ToolbarNewWorkspaceButton(machines: [.sample(name: "Playground")], recents: .samples) { _ in }
        .padding()
}

#Preview("In a narrow sidebar") {
    ToolbarNewWorkspaceButton(recents: .samples, showsArrow: false) { _ in }
        .padding()
}

#Preview("Nowhere to add one") {
    ToolbarNewWorkspaceButton(machines: [.sample(name: "Playground")], canAdd: false) { _ in }
        .padding()
}
