//
//  PaneCommandMenus.swift
//  Zutto
//

import SwiftUI

/// The Window menu's items for the panes of a split tab: Select Pane ▸ by side, Move
/// Pane ▸ with To New Tab, and Unsplit All. The submenus' items read the side alone, as
/// their titles say the rest. Each item is greyed out while it would do nothing, as
/// every command is.
struct PaneCommandMenus: View {
    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    var body: some View {
        Menu("Select Pane") {
            CommandButton(.goToSplit(.left), title: "Left", store: store)
            CommandButton(.goToSplit(.right), title: "Right", store: store)
            CommandButton(.goToSplit(.up), title: "Up", store: store)
            CommandButton(.goToSplit(.down), title: "Down", store: store)
        }

        Menu("Move Pane") {
            CommandButton(.movePane(.left), title: "Left", store: store)
            CommandButton(.movePane(.right), title: "Right", store: store)
            CommandButton(.movePane(.up), title: "Up", store: store)
            CommandButton(.movePane(.down), title: "Down", store: store)

            Divider()

            CommandButton(.movePaneToNewTab, title: "To New Tab", store: store)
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
