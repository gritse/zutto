//
//  TerminalSessionManaging.swift
//  Hangar
//

/// Runs the terminals behind a window's tabs. A session is a terminal view and its shell;
/// it lives here, not in the state and not in the views, so it survives tab switches.
protocol TerminalSessionManaging: AnyObject {
    /// Receives what the terminal of a tab reports: a new title, a shell that exited.
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void { get set }

    /// Starts a shell for the tab, styled with `config`.
    ///
    /// - Parameters:
    ///   - shell: Which way the tab's shell runs, as the state has it.
    ///   - directory: Where the shell starts. `nil`, or a directory that is gone, means
    ///     the home directory. A shell on another machine starts in the home folder
    ///     there, whatever this says.
    ///   - machine: The machine the tab's session runs on, or `nil` for this Mac. A
    ///     tab on another machine is always behind the relay.
    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?, on machine: RemoteMachine?)

    /// Connects the tab to a session it ran in before, which may still be there. The
    /// tab reports `attached` once the session has painted a view for it, or
    /// `sessionLost` when the session is gone or cannot be spoken to.
    ///
    /// - Parameter machine: The machine the session is on, or `nil` for this Mac.
    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config, on machine: RemoteMachine?)

    /// Ends the tab's shell and releases its terminal.
    func end(_ tab: WorkspaceTab.ID)

    /// Ends a session a tab ran in by its process, at once and without speaking to
    /// it, shell included: a session the tab cannot tell to end, or one the app
    /// leaves for good. Which sessions those are is the reducer's to say. The tab's
    /// terminal is not touched by this.
    ///
    /// - Parameter machine: The machine the session is on, or `nil` for this Mac. A
    ///   machine is asked to end the session, and nobody waits for its answer: one
    ///   that is not reached keeps it.
    func endNow(_ tab: WorkspaceTab.ID, session: SessionID, on machine: RemoteMachine?)

    /// Lets go of the tab's session without ending its shell, and releases the
    /// tab's terminal: the tab stays, and is connected again later, or started anew.
    /// Nothing happens for a tab without a session.
    func letGo(_ tab: WorkspaceTab.ID)

    /// Ends the connection every tab of a machine shares, at once. The sessions on
    /// the machine run on.
    func disconnect(from machine: RemoteMachine)

    /// The line a person enters in a terminal to log in to the machine.
    func loginCommand(for machine: RemoteMachine) -> String

    /// Hands the tab's session to its new id, after the tab moved to another workspace.
    /// The shell keeps running and reports with the new id from now on. Nothing happens
    /// when the tab has no session, or the new id has one already.
    func move(_ tab: WorkspaceTab.ID, to newTab: WorkspaceTab.ID)

    /// Gives a tab behind the relay a fresh terminal view, painted from its headless
    /// terminal, in place of the one it has or does not have. The tab reports
    /// `attached` once the fresh view shows it. Nothing happens for a tab that runs
    /// its own shell.
    func reattach(_ tab: WorkspaceTab.ID)

    /// Leaves a tab behind the relay without a terminal view. Its shell runs on. The
    /// tab reports `detached` once it is so. Nothing happens for a tab that runs its
    /// own shell.
    func detach(_ tab: WorkspaceTab.ID)

    /// Restyles every running terminal.
    func apply(_ config: Config)

    /// Gives keyboard focus to the tab's terminal, if it is on screen.
    func focus(_ tab: WorkspaceTab.ID)

    /// Clears the screen and the scrollback of the tab's terminal. A shell that sits idle
    /// at its prompt draws the prompt again; a full-screen program is left as it is.
    func clear(_ tab: WorkspaceTab.ID)

    /// Searches the tab's terminal, screen and scrollback, for `text` and goes to a
    /// match: selects it and scrolls it into view.
    ///
    /// - Returns: Where that match is among all matches. No match is zero of zero.
    func search(
        for text: String,
        isCaseSensitive: Bool,
        _ direction: SearchDirection,
        in tab: WorkspaceTab.ID
    ) -> SearchMatches

    /// Forgets the search in the tab's terminal and takes the selection off its match.
    func clearSearch(in tab: WorkspaceTab.ID)

    /// The text that is selected in the tab's terminal, or `nil` when nothing is.
    func selectedText(in tab: WorkspaceTab.ID) -> String?

    /// Enters a command in the tab's shell, as if it had been typed and Return pressed.
    /// It waits until the shell shows its first prompt, so that the command is not
    /// printed twice: once as it arrives and once when the shell reads it.
    func enter(_ command: String, in tab: WorkspaceTab.ID)

    /// Says in the tab's terminal that its shell ended right after it started. The
    /// terminal stays, with what the shell printed above the message.
    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?)

    /// The name of a process the tab's shell is running, or `nil` when the shell is idle.
    func runningProcess(in tab: WorkspaceTab.ID) -> String?

    /// The program in the foreground of the tab's terminal, or `nil` when the shell
    /// sits at its prompt.
    func foregroundProgram(in tab: WorkspaceTab.ID) -> RunningProgram?

    /// The directory the tab's shell is in, or `nil` when that is not known, for
    /// example because the shell has not started yet.
    func currentDirectory(in tab: WorkspaceTab.ID) -> String?

    /// The view showing the tab's terminal, while its session is running. `nil` also
    /// while a tab behind the relay is detached.
    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)?
}

extension TerminalSessionManaging {
    /// Starts a shell for a tab on this Mac.
    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        start(tab, shell: shell, config: config, directory: directory, on: nil)
    }

    /// Connects a tab to a session it ran in before on this Mac.
    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config) {
        rejoin(tab, session: session, config: config, on: nil)
    }

    /// Ends a session on this Mac by its process.
    func endNow(_ tab: WorkspaceTab.ID, session: SessionID) {
        endNow(tab, session: session, on: nil)
    }
}
