//
//  RenewSessionsCommandButton.swift
//  Zutto
//

import SwiftUI

/// The Zutto menu's "Restart Sessions From Before the Update…", there only while a
/// session of this Mac runs on the Zutto Agent from before an update.
struct RenewSessionsCommandButton: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        if store?.showsRenewSessionsCommand == true {
            CommandButton(.renewSessions, store: store)
        }
    }
}

#Preview {
    VStack {
        RenewSessionsCommandButton(store: .preview())
        RenewSessionsCommandButton(store: nil)
    }
    .padding()
}
