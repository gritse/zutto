//
//  TerminalSession.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// One tab's terminal and its login shell, with everything that is kept about them while
/// the tab is open. Ending the session ends all of it.
///
/// The shell runs in one of two ways, which is decided when the tab opens: the terminal
/// view runs it itself, or, with `experimental-relay`, the session holds it and its
/// output passes a headless terminal on the way to the view. What differs between them
/// is behind `TabShell`.
///
/// What the shell and the terminal tell is in `TerminalSession+Reports.swift`, and what
/// is asked of the running shell in `TerminalSession+Shell.swift`.
final class TerminalSession {
    /// The tab the session belongs to, which it reports with. It changes when the tab
    /// moves to another workspace.
    private(set) var tab: WorkspaceTab.ID

    /// The view that shows the terminal. It stays alive here while its tab is off screen.
    let terminal: any TabTerminal

    /// The tab's shell, and the way its output reaches the terminal.
    let shell: any TabShell

    /// Receives what the terminal reports: a new title, a shell that exited.
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    /// When the shell was started, to tell how long it ran when it ends.
    private(set) var shellStartedAt: ContinuousClock.Instant?

    /// Whether a key was pressed in the terminal since it was created. A command the
    /// app means to enter for the person is not entered on top of what they typed.
    private(set) var keyWasPressed = false

    /// The wait for the shell's first prompt, which a command for the shell is entered at.
    let firstPrompt = FirstPromptWait()

    /// What follows 300 milliseconds after Return was pressed: long enough for a `cd`
    /// to have run. The command is reported with where the shell is then, and a program
    /// that is gone is forgotten. One report waits, so holding Return down makes one.
    let afterReturn = Debouncer<WorkspaceTab.ID>(delay: .milliseconds(300))

    private var hasEnded = false

    /// Creating a session starts no shell: `start(in:)` does.
    init(tab: WorkspaceTab.ID, config: Config) {
        self.tab = tab

        if config.usesRelay {
            let terminal = RelayedTerminalView(frame: .zero)

            self.terminal = terminal
            shell = RelayedShell(terminal: terminal)
        } else {
            let terminal = HangarTerminalView(frame: .zero)

            self.terminal = terminal
            shell = DirectShell(terminal: terminal)
        }

        terminal.config = config
        listenToShell()

        terminal.keyPressed = { [weak self] in
            self?.keyWasPressed = true
        }

        terminal.returnPressed = { [weak self] in
            self?.reportCommandSoon()
        }
    }

    /// Starts the login shell.
    ///
    /// - Parameter directory: Where the shell starts. `nil`, or a directory that is
    ///   gone, means the home directory.
    func start(in directory: String?) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        guard let directory else {
            startShell(in: home)
            return
        }

        // Whether a saved directory is still there can take a while to find out, on a
        // volume that does not answer. The terminal is on screen meanwhile, without a shell.
        Task {
            let directory = await StartDirectory.resolve(directory, fallback: home)

            // The tab may have closed while the check ran.
            guard !hasEnded else {
                return
            }

            startShell(in: directory)
        }
    }

    private func startShell(in directory: String) {
        let account = UserAccount.current
        let shell = account.shell

        let environment = ShellEnvironment.make(
            from: ProcessInfo.processInfo.environment,
            shell: shell,
            version: Bundle.main.marketingVersion,
            account: account
        )

        shellStartedAt = .now

        // A leading dash in argv[0] makes the shell run as a login shell.
        self.shell.start(
            executable: shell,
            environment: environment,
            name: "-" + (shell as NSString).lastPathComponent,
            directory: directory
        )
    }

    /// Ends the shell and releases the terminal. Nothing is reported from then on, and
    /// nothing that was waiting to happen in the session happens.
    func end() {
        hasEnded = true

        // The tab is already gone from the state, so its terminal must not report back.
        shell.stopReporting()
        firstPrompt.cancel()
        afterReturn.cancel(tab)

        let window = terminal.window
        let hadFocus = window?.firstResponder === terminal

        hangUp()
        shell.terminate()
        terminal.updateUiClosed()
        terminal.removeFromSuperview()

        // AppKit keeps the view that last had keyboard focus until focus moves again, and
        // that kept a closed terminal, with its shell, alive: after the last workspace was
        // closed, no other terminal took focus. Focus is moved once more so AppKit lets the
        // terminal go. A terminal that comes on screen next takes focus as usual.
        if hadFocus {
            window?.makeFirstResponder(nil)
        }
    }

    /// Hands the session to the tab's new id, after the tab moved to another workspace.
    /// What it reports from now on carries the new id, and a report of a command that
    /// was entered just before, which waits under the old one, waits under the new one.
    func move(to newTab: WorkspaceTab.ID) {
        let reportWasDue = afterReturn.isScheduled(tab)

        afterReturn.cancel(tab)
        tab = newTab

        if reportWasDue {
            reportCommandSoon()
        }
    }

    /// Gives keyboard focus to the terminal, if it is on screen.
    func focus() {
        terminal.window?.makeFirstResponder(terminal)
    }

    /// How long a shell has to exit after the hangup before it is killed.
    private static let hangUpGrace = Duration.seconds(3)

    /// Ends the shell and what runs in it, as closing a terminal window does.
    ///
    /// `terminate()` sends SIGTERM, which an interactive shell ignores. Without a hangup
    /// the shell would live until the terminal view is freed and closes its pty, which
    /// is later than the close whenever something still holds the view, as AppKit held
    /// the last focused one (see `end`).
    private func hangUp() {
        guard let process = shell.process, process.running else {
            return
        }

        let shell = process.shellPid
        let foreground = tcgetpgrp(process.childfd)

        // A program the shell started, such as an editor, has a process group of its own.
        if foreground > 0, foreground != shell {
            killpg(foreground, SIGHUP)
        }

        // The shell leads its own process group, which also holds what it started
        // without job control. It passes the hangup on to its jobs before it exits.
        killpg(shell, SIGHUP)

        // A shell that traps the hangup is killed. Once the process is gone, it has
        // exited or the freed terminal has already closed its pty.
        Task { [weak process] in
            try? await Task.sleep(for: Self.hangUpGrace)

            guard let process, process.running else {
                return
            }

            kill(process.shellPid, SIGKILL)
        }
    }
}
