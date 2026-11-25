//
//  TerminalEvent.swift
//  Hangar
//

/// What a terminal reports about itself. The terminal only says what happened; what it
/// means for the tab is decided by the tabs reducer.
nonisolated enum TerminalEvent: Equatable, Sendable {
    /// The terminal has a new title.
    case titleChanged(String)

    /// The shell was found in this directory, shortly after a command was entered.
    case directoryChanged(String)

    /// The shell ended, with this exit code when the system gave one.
    case exited(code: Int32?)
}
