//
//  WorkspacesStore+Commands.swift
//  Zutto
//

extension WorkspacesStore {
    /// The commands that would do something in the window as it is. A menu item reads
    /// this, and is drawn again when the set changes, not on every change to the window.
    var enabledCommands: Set<AppCommand> {
        observed(\.enabledCommands, as: \.enabledCommands)
    }

    /// The window in front, which the menu is about, or `nil` with none.
    var frontWindow: FrontWindow? {
        observed(\.frontWindow, as: \.frontWindow)
    }

    /// Whether the menu shows the commands for a tab on the relay.
    var showsRelayCommands: Bool {
        observed(\.showsRelayCommands, as: \.showsRelayCommands)
    }

    /// Whether the menu shows "End All Sessions and Quit…".
    var showsEndEverythingCommand: Bool {
        observed(\.showsEndEverythingCommand, as: \.showsEndEverythingCommand)
    }

    /// Whether the menu shows "Restart Sessions From Before the Update…".
    var showsRenewSessionsCommand: Bool {
        observed(\.showsRenewSessionsCommand, as: \.showsRenewSessionsCommand)
    }

    /// Why "Import Claude Code Sessions…" cannot be used now, which the menu says
    /// under it, or `nil`.
    var claudeImportUnavailable: String? {
        observed(\.claudeImportUnavailable, as: \.claudeImportUnavailable)
    }

    /// Whether the menu shows the commands for a tab on another machine.
    var showsRemoteCommands: Bool {
        observed(\.showsRemoteCommands, as: \.showsRemoteCommands)
    }

    /// Does what the command says in the window as it is now, as choosing its menu item
    /// does. A command that would do nothing there sends nothing.
    func perform(_ command: AppCommand) {
        guard let action = command.action(in: state) else {
            return
        }

        send(action)
    }

    /// Does what the command on these keys says, as its menu item does. Keys with Command
    /// are the menu's own to find.
    ///
    /// - Returns: Whether the keys are a command's, also of one that would do nothing now:
    ///   they are not typed into the shell then either.
    func perform(_ stroke: KeyStroke) -> Bool {
        guard !stroke.isTyping, !stroke.modifiers.contains(.command), let command = state.config.keybindings.command(on: stroke) else {
            return false
        }

        perform(command)

        return true
    }
}
