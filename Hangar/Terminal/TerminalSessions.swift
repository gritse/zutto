//
//  TerminalSessions.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// Owns the live terminals of one window: one terminal view and login shell per tab.
/// A terminal stays alive here while its tab is off screen.
final class TerminalSessions: NSObject, TerminalSessionManaging, LocalProcessTerminalViewDelegate {
    var onAction: (WorkspacesAction) -> Void = { _ in }

    private var terminals: [WorkspaceTab.ID: HangarTerminalView] = [:]

    /// Asks where a tab's shell is, 300 milliseconds after Return was pressed in it: long
    /// enough for a `cd` to have run. One question waits per tab, so holding Return down
    /// asks once.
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

        terminal.terminate()
        terminal.updateUiClosed()
        terminal.removeFromSuperview()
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
            guard let self, let directory = currentDirectory(in: tab) else {
                return
            }

            onAction(.tabs(.directoryChanged(tab, directory), in: tab.workspace))
        }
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

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        guard let tab = (source as? HangarTerminalView)?.tabID else {
            return
        }

        onAction(.tabs(.titleChanged(tab, title), in: tab.workspace))
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    /// A shell that exits closes its tab.
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard let tab = (source as? HangarTerminalView)?.tabID else {
            return
        }

        onAction(.tabs(.closeTab(tab), in: tab.workspace))
    }
}
