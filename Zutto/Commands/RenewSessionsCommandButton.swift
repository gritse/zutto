//
//  RenewSessionsCommandButton.swift
//  Zutto
//

import SwiftUI

/// The Zutto menu's "Restart Sessions From Before the Update…", there only while a
/// session of this Mac runs on the Zutto Agent from before an update.
struct RenewSessionsCommandButton: View {
    let store: WorkspacesStore

    var body: some View {
        if store.showsRenewSessionsCommand {
            CommandButton(.renewSessions, store: store)
        }
    }
}

#Preview {
    VStack {
        RenewSessionsCommandButton(store: .preview())
    }
    .padding()
}
