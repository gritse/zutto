//
//  RemoteCommandButtons.swift
//  Hangar
//

import SwiftUI

/// The menu item for a tab on another machine, "Reconnect Tab", which the menu has only
/// while a workspace is on one.
///
/// A view of its own, and not a condition in the menu's commands, as
/// `RelayCommandButtons` is: its body is read again when what it read of the store
/// changes, which makes the item come and go with the workspaces.
struct RemoteCommandButtons: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        if store?.showsRemoteCommands == true {
            CommandButton(.reconnectTab, store: store)
        }
    }
}

#Preview {
    VStack {
        RemoteCommandButtons(store: .preview(machines: [.sample(name: "Playground")]))
        RemoteCommandButtons(store: .preview())
        RemoteCommandButtons(store: nil)
    }
    .padding()
}
