//
//  RecentDirectoriesMenu.swift
//  Zutto
//

import SwiftUI

/// The File menu's "Recent Directories": a workspace in one of them, or in one the
/// person chooses, and Clear Menu.
///
/// A view of its own, as `NewWorkspaceOnMenu` is: its body is read again when the
/// directories change.
struct RecentDirectoriesMenu: View {
    let store: WorkspacesStore

    var body: some View {
        Menu("Recent Directories") {
            if !store.recentDirectoryItems.isEmpty {
                RecentDirectoryItems(items: store.recentDirectoryItems) { directory in
                    store.send(.recentDirectories(.chosen(directory)))
                }

                Divider()
            }

            ChooseDirectoryButton(isEnabled: store.canChooseDirectory) {
                store.send(.recentDirectories(.chooseRequested))
            }

            Divider()

            Button("Clear Menu") {
                store.send(.recentDirectories(.cleared))
            }
            .disabled(!store.hasRecentDirectories)
        }
        .disabled(store.frontWindow != .own)
    }
}

#Preview {
    VStack {
        RecentDirectoriesMenu(store: .preview())
    }
    .padding()
}
