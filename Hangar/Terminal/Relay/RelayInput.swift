//
//  RelayInput.swift
//  Hangar
//

/// What happens to a tab's shell and its window that the relay has to know of, in the
/// order it happened.
nonisolated enum RelayInput: Equatable, Sendable {
    /// The shell, or a program in it, printed these bytes.
    case shellPrinted([UInt8])

    /// The app itself has these bytes to show in the terminal: the sequences that clear
    /// it, or the message that the shell ended.
    case appPrinted([UInt8])

    /// The window's terminal has this size now, in cells or in the pixels of a cell.
    case windowResized(TerminalSize)

    /// The window's terminal was styled, with these colors. It is styled again whenever
    /// its settings or the appearance change, and each time it takes these colors back,
    /// whatever a program had set meanwhile. So this is put in every time, also with
    /// the colors it had before.
    case windowRestyled(WindowColors)

    /// A window's terminal, fresh or reset, is to show the tab from here on. It gets a
    /// paint of everything put in before this, and then what is put in after it.
    case windowAttached

    /// The tab has no window's terminal from here on. What the shell prints is kept
    /// by the headless terminal alone, which answers every question meanwhile.
    case windowDetached

    /// The program that reported its status is gone without withdrawing it.
    case programStatusCleared

    /// No shell could be started: there is no pty, or no process. The text says why, in
    /// the words of the system and not for the person to read as it is.
    case shellFailedToStart(String)

    /// The shell ended, with this exit code, or `nil` when a signal ended it.
    case shellExited(code: Int32?)
}
