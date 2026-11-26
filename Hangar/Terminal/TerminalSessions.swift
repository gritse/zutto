//
//  TerminalSessions.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// Owns the live terminals of one window: one terminal view and login shell per tab.
/// A terminal stays alive here while its tab is off screen.
final class TerminalSessions: NSObject, TerminalSessionManaging {
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    private var terminals: [WorkspaceTab.ID: HangarTerminalView] = [:]

    /// Asks where a tab's shell is, 300 milliseconds after Return was pressed in it: long
    /// enough for a `cd` to have run. One question waits per tab, so holding Return down
    /// asks once. The same moment is used to forget a program that is gone.
    private let directoryChecks = Debouncer<WorkspaceTab.ID>(delay: .milliseconds(300))

    func start(_ tab: WorkspaceTab.ID, config: Config, directory: String?) {
        guard terminals[tab] == nil else {
            return
        }

        let terminal = HangarTerminalView(frame: .zero)

        terminal.tabID = tab
        terminal.config = config
        terminal.processDelegate = self

        terminal.returnPressed = { [weak self] in
            self?.reportDirectorySoon(of: tab)
        }

        terminals[tab] = terminal

        let home = FileManager.default.homeDirectoryForCurrentUser.path

        guard let directory else {
            startShell(in: terminal, directory: home)
            return
        }

        // Whether a saved directory is still there can take a while to find out, on a
        // volume that does not answer. The terminal is on screen meanwhile, without a shell.
        Task {
            let directory = await StartDirectory.resolve(directory, fallback: home)

            // The tab may have closed while the check ran.
            guard terminals[tab] === terminal else {
                return
            }

            startShell(in: terminal, directory: directory)
        }
    }

    private func startShell(in terminal: HangarTerminalView, directory: String) {
        let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"

        terminal.shellStartedAt = .now

        // A leading dash in argv[0] makes the shell run as a login shell.
        terminal.startProcess(
            executable: shell,
            execName: "-" + (shell as NSString).lastPathComponent,
            currentDirectory: directory
        )
    }

    func end(_ tab: WorkspaceTab.ID) {
        guard let terminal = terminals.removeValue(forKey: tab) else {
            return
        }

        // The tab is already gone from the state, so its terminal must not report back.
        terminal.processDelegate = nil
        directoryChecks.cancel(tab)

        let window = terminal.window
        let hadFocus = window?.firstResponder === terminal

        hangUp(terminal)
        terminal.terminate()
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

    /// How long a shell has to exit after the hangup before it is killed.
    private static let hangUpGrace = Duration.seconds(3)

    /// Ends the shell and what runs in it, as closing a terminal window does.
    ///
    /// `terminate()` sends SIGTERM, which an interactive shell ignores. Without a hangup
    /// the shell would live until the terminal view is freed and closes its pty, which
    /// is later than the close whenever something still holds the view, as AppKit held
    /// the last focused one (see `end`).
    private func hangUp(_ terminal: HangarTerminalView) {
        guard let process = terminal.process, process.running else {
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

    func apply(_ config: Config) {
        for terminal in terminals.values {
            terminal.config = config
        }
    }

    func focus(_ tab: WorkspaceTab.ID) {
        guard let terminal = terminals[tab] else {
            return
        }

        terminal.window?.makeFirstResponder(terminal)
    }

    func clear(_ tab: WorkspaceTab.ID) {
        guard let terminal = terminals[tab], let process = terminal.process, process.running else {
            return
        }

        // A full-screen program, such as an editor, draws on a screen of its own and does
        // not know when it is wiped. Clearing it would leave a blank window.
        guard terminal.terminalInputStateSnapshot()?.isAlternateBuffer == false else {
            return
        }

        // Erase the screen, erase the scrollback, and put the cursor at the top.
        terminal.feed(text: "\u{1B}[2J\u{1B}[3J\u{1B}[H")

        // The prompt was erased with the rest. An idle shell draws it again when it is
        // sent a form feed, which is Ctrl+L. A running program would get the form feed
        // as input, so it is sent nothing.
        if runningProcess(in: tab) == nil {
            terminal.send(txt: "\u{0C}")
        }
    }

    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?) {
        guard let terminal = terminals[tab] else {
            return
        }

        var message = String(localized: "The shell ended right after it started.")

        if let code {
            message = String(localized: "The shell ended right after it started, with exit code \(code).")
        }

        let advice = String(localized: "This tab stays open so that you can read what it printed. Close it when you are done.")

        terminal.feed(text: "\r\n\(message)\r\n\(advice)\r\n")
    }

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        guard let process = terminals[tab]?.process, process.running else {
            return nil
        }

        return ProcessInspector.runningProcess(shell: process.shellPid, descriptor: process.childfd)
    }

    /// Reports where the tab's shell is, a moment from now. A command was just entered,
    /// and it may have been a `cd`.
    private func reportDirectorySoon(of tab: WorkspaceTab.ID) {
        directoryChecks.schedule(tab) { [weak self] in
            guard let self else {
                return
            }

            forgetProgramThatIsGone(in: tab)

            guard let directory = currentDirectory(in: tab) else {
                return
            }

            onEvent(tab, .directoryChanged(directory))
        }
    }

    /// Drops what a program reported about itself, once the shell is back at its prompt.
    ///
    /// A program that exits withdraws its status itself. One that was killed says nothing
    /// more, and its last report would mark the tab for as long as the tab is open.
    ///
    /// Only the terminal's foreground counts. A job the shell runs in the background is
    /// not the program that reported, so it must not keep the marks.
    private func forgetProgramThatIsGone(in tab: WorkspaceTab.ID) {
        guard let terminal = terminals[tab], !terminal.programStatusRecords.isEmpty else {
            return
        }

        guard let process = terminal.process, process.running else {
            return
        }

        guard ProcessInspector.isShellInForeground(shell: process.shellPid, descriptor: process.childfd) else {
            return
        }

        terminal.clearProgramStatus()
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        guard let process = terminals[tab]?.process, process.running else {
            return nil
        }

        return ProcessInspector.currentDirectory(of: process.shellPid)
    }

    func terminal(for tab: WorkspaceTab.ID) -> HangarTerminalView? {
        terminals[tab]
    }
}
