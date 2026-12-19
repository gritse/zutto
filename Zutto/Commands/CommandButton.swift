//
//  CommandButton.swift
//  Zutto
//

import SwiftUI

/// The menu item of one command. It shows the command's title, carries the key the
/// config gives it, and has the window's store do what the command says. It is greyed
/// out while the command would do nothing.
struct CommandButton: View {
    let command: AppCommand

    /// The store of the window, or `nil` when the app has no window to act on.
    let store: WorkspacesStore?

    /// What the item reads in a submenu whose title says the rest, or `nil` for the
    /// command's own title.
    let title: LocalizedStringResource?

    init(_ command: AppCommand, title: LocalizedStringResource? = nil, store: WorkspacesStore?) {
        self.command = command
        self.title = title
        self.store = store
    }

    var body: some View {
        Button {
            store?.perform(command)
        } label: {
            Text(title ?? command.title(closesAPane: store?.closesAPane == true))
        }
        .keyboardShortcut(store?.config.keybindings[command]?.keyboardShortcut)
        .disabled(store?.enabledCommands.contains(command) != true)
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
