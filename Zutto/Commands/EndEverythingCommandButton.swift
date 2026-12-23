//
//  EndEverythingCommandButton.swift
//  Zutto
//

import SwiftUI

/// The Zutto menu's "End All Sessions and Quit…", there only while this Mac's tabs
/// are its agent's catalog.
struct EndEverythingCommandButton: View {
    let store: WorkspacesStore

    var body: some View {
        if store.showsEndEverythingCommand {
            CommandButton(.endEverything, store: store)
        }
    }
}

#Preview {
    VStack {
        EndEverythingCommandButton(store: .preview())
    }
    .padding()
}
