//
//  TerminalEvent.swift
//  Zutto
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

    /// A session was started for the tab, which the tab runs in from now on. Only a
    /// tab behind the relay reports this.
    case sessionStarted(SessionID)

    /// A fresh terminal view was painted from the tab's headless terminal and shows the
    /// tab from now on, in place of the view it had, if it had one. Only a tab behind
    /// the relay reports this.
    ///
    /// - Parameters:
    ///   - title: The title a program gave the terminal, as the paint has it, or
    ///     `nil` when none did.
    ///   - status: What the program in the terminal reports about itself, as the
    ///     paint has it.
    ///
    ///   A tab that was open all along was told both as they changed. A tab that
    ///   found its session again after a launch learns them here.
    case attached(title: String?, status: ProgramStatus?)

    /// The tab has no terminal view any more. Its shell runs on. Only a tab behind the
    /// relay reports this.
    case detached

    /// The tab's session is gone without the window having let go of it, for this
    /// reason: it could not be started, went away, or cannot be spoken to. Only a
    /// tab behind the relay reports this.
    case sessionLost(SessionLoss)

    /// The terminal view took the keyboard: the person clicked it, or it was given
    /// the keyboard. In a split this focuses its pane.
    case focused

    /// The shell ended.
    ///
    /// - Parameters:
    ///   - code: Its exit code, or `nil` when it was ended by a signal.
    ///   - ranFor: How long it had been running, or `nil` when that is not known.
    case exited(code: Int32?, ranFor: Duration?)
}
