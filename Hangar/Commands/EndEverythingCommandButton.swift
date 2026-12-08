//
//  EndEverythingCommandButton.swift
//  Hangar
//

import SwiftUI

/// The Hangar menu's "End All Sessions and Quit…", there only while this Mac's tabs
/// are its agent's catalog.
struct EndEverythingCommandButton: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        if store?.showsEndEverythingCommand == true {
            CommandButton(.endEverything, store: store)
        }
    }
}

#Preview {
    VStack {
        EndEverythingCommandButton(store: .preview())
        EndEverythingCommandButton(store: nil)
    }
    .padding()
}
