//
//  CommandButton.swift
//  Zutto
//

import SwiftUI

/// The menu item of one command. It shows the command's title, carries the key the
/// config gives it, and has the window's store do what the command says. It is greyed
/// out while the command would do nothing, and keeps its key: AppKit goes on missing keys that
/// were pressed once while no item had them, until a menu is opened.
struct CommandButton: View {
    let command: AppCommand

    let store: WorkspacesStore

    /// What the item reads in a submenu whose title says the rest, or `nil` for the
    /// command's own title.
    let title: LocalizedStringResource?

    init(_ command: AppCommand, title: LocalizedStringResource? = nil, store: WorkspacesStore) {
        self.command = command
        self.title = title
        self.store = store
    }

    var body: some View {
        Button {
            store.perform(command)
        } label: {
            Text(title ?? command.title(closesAPane: store.closesAPane))
        }
        .keyboardShortcut(store.config.keybindings[command]?.keyboardShortcut)
        .disabled(!store.enabledCommands.contains(command))
    }
}

#Preview {
    VStack {
        CommandButton(.newTab, store: .preview())
        CommandButton(.goToTab(3), store: .preview())
    }
    .padding()
}
