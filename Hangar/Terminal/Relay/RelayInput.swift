//
//  RelayInput.swift
//  Hangar
//

/// What happens to a tab's shell and its window that the relay has to know of, in the
/// order it happened.
nonisolated enum RelayInput: Equatable, Sendable {
    /// The shell was started: it has a process now, which nothing else says before it
    /// prints for the first time.
    case shellStarted

    /// The shell, or a program in it, printed these bytes.
    case shellPrinted([UInt8])

    /// The shell is due a look, though there is no news of it. The relay puts this
    /// in itself, a while after the shell last started or printed and again from
    /// then on (`TerminalRelay+Processes.swift`): a shell echoes the Return that
    /// enters a command before it starts the program, so with that last read the
    /// shell still had the terminal, and a program that prints nothing causes no
    /// other read.
    case lookAtShell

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

    /// Whether the shell is looked at with this: it started, printed, ended or could
    /// not be started, or a look is due. What the shell is to the system may be
    /// something else after each of them, and after nothing the window or the app does.
    var isNewsOfTheShell: Bool {
        switch self {
        case .shellStarted, .shellPrinted, .lookAtShell, .shellFailedToStart, .shellExited:
            true

        case .appPrinted, .windowResized, .windowRestyled, .windowAttached, .windowDetached, .programStatusCleared:
            false
        }
    }
}
