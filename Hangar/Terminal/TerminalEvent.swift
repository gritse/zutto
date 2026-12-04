//
//  TerminalEvent.swift
//  Hangar
//

/// What a terminal reports about itself. The terminal only says what happened; what it
/// means for the tab is decided by the tabs reducer.
nonisolated enum TerminalEvent: Equatable, Sendable {
    /// The terminal has a new title.
    case titleChanged(String)

    /// Return was pressed in the terminal a moment ago, while its shell was running: a
    /// command may have been entered. Whether that was at the shell or inside a program
    /// is for the reducer to tell.
    ///
    /// - Parameter directory: Where the shell is now, or `nil` when it cannot tell.
    case commandEntered(directory: String?)

    /// A program reported its status in the terminal: who it is and what it is doing.
    /// `nil` once no program reports one any more.
    case programStatusChanged(ProgramStatus?)

    /// A fresh terminal view was painted from the tab's headless terminal and shows the
    /// tab from now on, in place of the view it had, if it had one. Only a tab behind
    /// the relay reports this.
    case attached

    /// The tab has no terminal view any more. Its shell runs on. Only a tab behind the
    /// relay reports this.
    case detached

    /// The tab's session is gone without the window having let go of it, for this
    /// reason: it could not be started, went away, or cannot be spoken to. Only a
    /// tab behind the relay reports this.
    case sessionLost(SessionLoss)

    /// The shell ended.
    ///
    /// - Parameters:
    ///   - code: Its exit code, or `nil` when it was ended by a signal.
    ///   - ranFor: How long it had been running, or `nil` when that is not known.
    case exited(code: Int32?, ranFor: Duration?)
}
