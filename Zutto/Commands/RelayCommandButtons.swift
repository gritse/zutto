//
//  RelayCommandButtons.swift
//  Zutto
//

import SwiftUI

/// The menu items for a tab on the relay, "Reattach Tab" and "Detach Tab", which the
/// menu has only with background sessions (`background-sessions`), or while a tab is
/// on the relay.
///
/// A view of its own, and not a condition in the menu's commands: the body of a view is
/// read again when what it read of the store changes, which makes the items come and go
/// with the setting.
struct RelayCommandButtons: View {
    let store: WorkspacesStore

    var body: some View {
        if store.showsRelayCommands {
            CommandButton(.reattachTab, store: store)
            CommandButton(.detachTab, store: store)
        }
    }
}

#Preview {
    VStack {
        RelayCommandButtons(store: .preview())
    }
    .padding()
}
