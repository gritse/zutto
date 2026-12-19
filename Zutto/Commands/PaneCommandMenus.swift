//
//  PaneCommandMenus.swift
//  Zutto
//

import SwiftUI

/// The Window menu's items for the panes of a split tab: Select Pane ▸ by side, Move
/// Pane ▸ with To New Tab, and Unsplit All. Each item is greyed out while it would do
/// nothing, as every command is.
struct PaneCommandMenus: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        Menu("Select Pane") {
            CommandButton(.goToSplit(.left), store: store)
            CommandButton(.goToSplit(.right), store: store)
            CommandButton(.goToSplit(.up), store: store)
            CommandButton(.goToSplit(.down), store: store)
        }

        Menu("Move Pane") {
            CommandButton(.movePane(.left), store: store)
            CommandButton(.movePane(.right), store: store)
            CommandButton(.movePane(.up), store: store)
            CommandButton(.movePane(.down), store: store)

            Divider()

            CommandButton(.movePaneToNewTab, store: store)
        }

        CommandButton(.unsplitAll, store: store)
    }
}

#Preview {
    VStack {
        PaneCommandMenus(store: nil)
    }
    .padding()
}
