//
//  WorkspaceCommands.swift
//  Hangar
//

import SwiftUI

/// Menu commands for tabs: ⌘T opens one, ⌘W closes one. They replace the system "Close"
/// item, so that ⇧⌘W closes the window, as in other tabbed Mac apps.
struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspacesStore) private var store

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") {
                store?.send(.newTab)
            }
            .keyboardShortcut("t")
            .disabled(store == nil)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Close Tab") {
                store?.send(.closeTabOrWindow)
            }
            .keyboardShortcut("w")
            .disabled(store == nil)

            Button("Close Window") {
                store?.send(.requestCloseWindow)
            }
            .keyboardShortcut("w", modifiers: [.command, .shift])
            .disabled(store == nil)
        }
    }
}
