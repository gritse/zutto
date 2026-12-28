//
//  RelayInput.swift
//  Zutto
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
    ///
    /// - Parameter ifChanged: Whether they are taken only when they are other ones
    ///   than were last put in: from a window that connects to a session that was
    ///   running without it, and does not know what the session was styled with.
    case windowRestyled(WindowColors, ifChanged: Bool = false)

    /// A window's terminal, fresh or reset, is to show the tab from here on. It gets a
    /// paint of everything put in before this, and then what is put in after it. While
    /// the headless terminal may be in the middle of a sequence, the paint waits for
    /// it to end, a while at most, and covers what was put in up to there
    /// (`RelayScreen+Attaching.swift`). Each of these gets a paint of its own, also one
    /// put in while another waits.
    case windowAttached

    /// The wait of a window's terminal for its paint is over, if it still waits: the
    /// paint comes now, and cuts short a sequence the headless terminal is still in.
    /// The relay puts this in itself, a while after the wait started
    /// (`TerminalRelay+Attaching.swift`), and only the wait of this round ends with it.
    case windowAttachIsDue(round: Int)

    /// The tab has no window's terminal from here on. What the shell prints is kept
    /// by the headless terminal alone, which answers every question meanwhile.
    case windowDetached

    /// A window connected to the session. It is told what the shell is to the system,
    /// whether or not that changed since a window was last told: this window was
    /// told nothing. The shell is looked at again from here on.
    case windowConnected

    /// The window that connects next takes this many bytes of pictures with each paint,
    /// 0 for none, and reads with SwiftTerm or with another terminal, of which less is
    /// known (`PictureSequences.using`, `GraphicsWatch`). A session that is told nothing
    /// sends none. It is put in for every window, before `windowConnected`, as the next
    /// one may take fewer.
    case windowTakesPictures(Int, isSwiftTerm: Bool)

    /// The window has shown most of what it was sent, and can take a piece of the
    /// pictures from before its paint (`TerminalRelay+Pictures.swift`). The relay asks
    /// the inbox to put this in.
    case windowHasRoom

    /// The window is gone, without having said so: its connection ended. The tab has
    /// no window's terminal from here on, as after `windowDetached`, and nobody to
    /// tell what the shell is to the system: it is not looked at until a window
    /// connects.
    case windowDisconnected

    /// The program that reported its status is gone without withdrawing it.
    case programStatusCleared

    /// No shell could be started: there is no pty, or no process. The text says why, in
    /// the words of the system and not for the person to read as it is.
    case shellFailedToStart(String)

    /// The shell ended, with this exit code, or `nil` when a signal ended it.
    case shellExited(code: Int32?)

    /// Whether the shell is looked at with this: it started, printed, ended or could
    /// not be started, a look is due, or a window connected, which is told what the
    /// shell is. What the shell is to the system may be something else after each of
    /// the others, and after nothing else the window or the app does.
    var isNewsOfTheShell: Bool {
        switch self {
        case .shellStarted, .shellPrinted, .lookAtShell, .shellFailedToStart, .shellExited, .windowConnected:
            true

        case .appPrinted, .windowResized, .windowRestyled, .windowAttached, .windowAttachIsDue, .windowDetached,
             .windowTakesPictures, .windowHasRoom, .windowDisconnected, .programStatusCleared:
            false
        }
    }
}
