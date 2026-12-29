//
//  TerminalSessionManaging.swift
//  Zutto
//

/// Runs the terminals behind a window's tabs. A session is a terminal view and its shell;
/// it lives here, not in the state and not in the views, so it survives tab switches.
protocol TerminalSessionManaging: AnyObject {
    /// Receives what the terminal of a tab reports: a new title, a shell that exited.
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void { get set }

    /// Receives the images a paste in a tab on another machine, or a drop onto it, would
    /// send there (`ImagePasteTrigger`), with what it came from, in place of pasting
    /// them or handing the key on. A tab on this Mac sends none, nor any with
    /// `remote-image-paste = false`.
    var onImagesPasted: (WorkspaceTab.ID, ImagePasteTrigger, ImagePasteOrigin) -> Void { get set }

    /// Receives what a program in a tab asks of the clipboard (OSC 52), in place of
    /// reading or writing it: the window decides, and types a read's reply
    /// (`type(_:in:)`).
    var onClipboardAsked: (WorkspaceTab.ID, ClipboardAsk) -> Void { get set }

    /// Which tab the window has focused now: a tab's view takes the keyboard when it
    /// lands in the window only when it is that one.
    var focusedTab: () -> WorkspaceTab.ID? { get set }

    /// Starts a shell on this Mac for the tab, styled with `config`.
    ///
    /// - Parameters:
    ///   - shell: Which way the tab's shell runs, as the state has it.
    ///   - directory: Where the shell starts. `nil`, or a directory that is gone, means
    ///     the home directory.
    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?)

    /// Connects the tab to a session on this Mac it ran in before, which may still be
    /// there. The tab reports `attached` once the session has painted a view for it,
    /// or `sessionLost` when the session is gone or cannot be spoken to.
    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config)

    /// Connects the tab to the holder of a Mac's catalog's session, by its socket on
    /// that Mac, through the agent's link there. It reports as `rejoin` does; a
    /// socket that is not known (`nil`) is a session that could not be reached.
    func attach(_ tab: WorkspaceTab.ID, socket: String?, config: Config, on machine: RemoteMachine)

    /// Has the tab's next connection to its catalog's session take it from whatever
    /// window shows it: the person's Take Back. Every other connection of a catalog's
    /// tab keeps another Zutto's window (`WireHello.keepsOthers`).
    func takeBack(_ tab: WorkspaceTab.ID)

    /// Ends the tab's shell and releases its terminal.
    func end(_ tab: WorkspaceTab.ID)

    /// Ends a session on this Mac a tab ran in by its process, at once and without
    /// speaking to it, shell included: a session the tab cannot tell to end, or one
    /// the app leaves for good. Which sessions those are is the reducer's to say. The
    /// tab's terminal is not touched by this.
    func endNow(_ tab: WorkspaceTab.ID, session: SessionID)

    /// Lets go of the tab's session without ending its shell, and releases the
    /// tab's terminal: the tab stays, and is connected again later, or started anew.
    /// Nothing happens for a tab without a session.
    func letGo(_ tab: WorkspaceTab.ID)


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

    /// Has a tab's terminal take no more typing, with a beep for each key, until its
    /// session is let go of, or it is to take typing again (`takeTyping`).
    func refuseTyping(in tab: WorkspaceTab.ID)

    /// Has a tab's terminal take typing again, which was refused for a while.
    func takeTyping(in tab: WorkspaceTab.ID)

    /// Gives the tab's terminal the keyboard, or, while it is not in the window, takes
    /// the keyboard from the terminal that has it.
    func focus(_ tab: WorkspaceTab.ID)

    /// Clears the screen and the scrollback of the tab's terminal. A shell that sits idle
    /// at its prompt draws the prompt again; a full-screen program is left as it is.
    func clear(_ tab: WorkspaceTab.ID)

    /// Opens the context menu of the tab's terminal, as a right-click in it does. A tab
    /// without a terminal in the window opens none.
    func showContextMenu(of tab: WorkspaceTab.ID)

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

    /// Pastes text into the tab's terminal, as the person's paste is: bracketed when
    /// the program asked for that. A tab without a terminal view takes nothing.
    ///
    /// - Returns: Whether the tab had a terminal view to take it.
    @discardableResult
    func paste(_ text: String, in tab: WorkspaceTab.ID) -> Bool

    /// Types text into the tab's terminal as keys would, unbracketed: a key the
    /// window took and hands on after all.
    func type(_ text: String, in tab: WorkspaceTab.ID)

    /// Says in the tab's terminal that its shell ended right after it started. The
    /// terminal stays, with what the shell printed above the message.
    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?)

    /// The name of a process the tab's shell is running, or `nil` when the shell is idle.
    func runningProcess(in tab: WorkspaceTab.ID) -> String?

    /// The program in the foreground of the tab's terminal, or `nil` when the shell
    /// sits at its prompt.
    func foregroundProgram(in tab: WorkspaceTab.ID) -> RunningProgram?

    /// What has the tab's terminal in its foreground, the shell or a program, as the
    /// shell's side last said it, on whichever machine it runs; `nil` when not known.
    func terminalForeground(in tab: WorkspaceTab.ID) -> TerminalForeground?

    /// The directory the tab's shell is in, or `nil` when that is not known, for
    /// example because the shell has not started yet.
    func currentDirectory(in tab: WorkspaceTab.ID) -> String?

    /// The view showing the tab's terminal, while its session is running. `nil` also
    /// while a tab behind the relay is detached.
    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)?
}
