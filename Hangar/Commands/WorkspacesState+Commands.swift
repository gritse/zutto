//
//  WorkspacesState+Commands.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The commands that would do something in this state. The others are greyed out
    /// in the menu, and their keys are left to the terminal.
    var enabledCommands: Set<AppCommand> {
        AppCommand.all.filter { $0.isEnabled(in: self) }
    }
}
