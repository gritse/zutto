//
//  RelayOutput.swift
//  Zutto
//

/// What the relay hands the window, in order.
///
/// What the headless terminal learns from the output, the title, the status of programs
/// and whether a full-screen program has the terminal, comes from here and not from the
/// window's own terminal, which reads the same bytes: a tab may be without a window's
/// terminal for a while, and is told all the same. herdr-core's holder reports the same
/// three from its side (`viewers.rs` 180–234 at `d214843`).
public nonisolated enum RelayOutput: Equatable, Sendable {
    /// What the window shows of something the shell printed: all of it, with `ST` in
    /// place of each question the headless terminal answered.
    ///
    /// While the tab has no window's terminal it comes with nothing to show, and
    /// still says that the shell printed, and how much.
    ///
    /// - Parameter read: How many bytes the shell printed for it. That many are to
    ///   be given back once the window has shown the output, which is what holds
    ///   back a shell that prints faster than the window shows.
    ///
    ///   The number does not travel over the session protocol. A window on the other
    ///   end is told the count of the bytes it got, and gives those back. What the
    ///   shell printed beyond them, the session's end gives back itself
    ///   (`SessionServer`): nobody else will.
    case shellPrinted([UInt8], read: Int)

    /// What the app itself has to show in the terminal.
    case appPrinted([UInt8])

    /// What the shell is to the system is this now: its process, and what has the
    /// foreground of its terminal. `nil` once it does not run. The session side looks
    /// when the shell started, each time it printed and when it ended, and tells a
    /// change before the output it noticed it with. So a window that is told that
    /// the shell ended knows by then that it does not run, and one that has shown a
    /// prompt knows that the shell has the foreground again, without asking.
    ///
    /// It also looks by itself while a shell runs, at gaps that grow to a few seconds
    /// (`TerminalRelay+Processes.swift`), for what changes without output. Such a
    /// change is told late, by as much as the gap that was running.
    case processesChanged(ShellProcesses?)

    /// A window connected to the session, and the shell is this to the system now:
    /// said whether or not it changed, because this window was told nothing.
    ///
    /// It also marks a place: every output before this one was for the window
    /// before, or for nobody, and what follows is for the window that connected.
    /// The session's end of the protocol hands a window nothing from before its
    /// place (`SessionServer`). To the window it travels as `processesChanged`
    /// does, and is read as one.
    case windowConnected(ShellProcesses?)

    /// No shell could be started, for this reason. What the person is told about it is
    /// for the side with the window to say, in their language.
    case shellFailedToStart(String)

    /// The shell ended, and the window has shown everything it printed.
    case shellExited(code: Int32?)

    /// The paint for a window's terminal that is to show the tab from here on. It covers
    /// every output before this one, and none after: what follows is for the terminal
    /// that read the paint.
    case painted(RelayPaint)

    /// The tab has no window's terminal from here on: every output before this one was
    /// for the terminal it had, and of what the shell prints next, nothing is shown.
    case detached

    /// A program gave the terminal this title. Of several titles set in what the shell
    /// printed at once, this is the last.
    case titleChanged(String)

    /// What programs report about themselves with the status protocol, OSC 7501, is
    /// this now. Empty once no program reports anything. From a session the records
    /// come with when each of their states began (`entered`), which is for its
    /// watchers: a window is sent them without.
    case programStatusChanged([RelayProgramStatus])

    /// A full-screen program took the terminal, on a screen of its own, or gave it back.
    case alternateScreenChanged(Bool)

    /// The shell said that it may be in another folder now: its script's signal at a
    /// prompt (`PromptSignal`), or a report of the folder by the person's setup or a
    /// program, OSC 7. Which folder is not said, and what a report named is never
    /// read here: whoever hears this asks the system where the shell is. Of several
    /// in what the shell printed at once, this is one, and it comes before a title
    /// set in the same output, so that a title that is taken down at a prompt never
    /// uncovers the folder from before.
    ///
    /// It is for the session's watchers alone, and no window is told it
    /// (`SessionServer`): a window has the folder from its agent.
    case directoryReported
}
