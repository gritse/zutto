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

    /// The program that reports its status in the terminal changed. It comes under the
    /// name the program gives itself, such as `claude-code`, and is `nil` once no
    /// program reports one any more.
    case programChanged(String?)

    /// The shell ended.
    ///
    /// - Parameters:
    ///   - code: Its exit code, or `nil` when it was ended by a signal.
    ///   - ranFor: How long it had been running, or `nil` when that is not known.
    case exited(code: Int32?, ranFor: Duration?)
}
