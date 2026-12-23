//
//  RemoteCommandButtons.swift
//  Zutto
//

import SwiftUI

/// The menu item for a tab on another machine, "Reconnect Tab", which the menu has only
/// while a workspace is on one.
///
/// A view of its own, and not a condition in the menu's commands, as
/// `RelayCommandButtons` is: its body is read again when what it read of the store
/// changes, which makes the item come and go with the workspaces.
struct RemoteCommandButtons: View {
    let store: WorkspacesStore

    var body: some View {
        if store.showsRemoteCommands {
            CommandButton(.reconnectTab, store: store)
        }
    }
}

#Preview {
    VStack {
        RemoteCommandButtons(store: .preview(machines: [.sample(name: "Playground")]))
        RemoteCommandButtons(store: .preview())
    }
    .padding()
}
