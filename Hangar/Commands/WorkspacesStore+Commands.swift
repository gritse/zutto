//
//  WorkspacesStore+Commands.swift
//  Hangar
//

extension WorkspacesStore {
    /// Does what the command says in the window as it is now, as choosing its menu item
    /// does. A command that would do nothing there sends nothing.
    func perform(_ command: AppCommand) {
        guard let action = command.action(in: state) else {
            return
        }

        send(action)
    }
}
