//
//  CommandButton.swift
//  Hangar
//

import SwiftUI

/// The menu item of one command. It shows the command's title, carries the key the
/// config gives it, and sends the command's action to the window's store. It is greyed
/// out while the command would do nothing.
struct CommandButton: View {
    let command: AppCommand

    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    init(_ command: AppCommand, store: WorkspacesStore?) {
        self.command = command
        self.store = store
    }

    var body: some View {
        Button {
            store?.send(command.action)
        } label: {
            Text(command.title)
        }
        .keyboardShortcut(store?.state.config.keybindings[command]?.keyboardShortcut)
        .disabled(!isEnabled)
    }

    private var isEnabled: Bool {
        store.map { command.isEnabled(in: $0.state) } ?? false
    }
}

#Preview {
    VStack {
        CommandButton(.newTab, store: .preview())
        CommandButton(.goToTab(3), store: .preview())
        CommandButton(.newWorkspace, store: nil)
    }
    .padding()
}
