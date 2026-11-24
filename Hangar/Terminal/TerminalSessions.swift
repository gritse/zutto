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

    func start(_ tab: WorkspaceTab.ID, config: Config) {
        guard terminals[tab] == nil else {
            return
        }

        let terminal = HangarTerminalView(frame: .zero)

        terminal.tabID = tab
        terminal.config = config
        terminal.processDelegate = self

        terminals[tab] = terminal

        let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"

        // A leading dash in argv[0] makes the shell run as a login shell.
        terminal.startProcess(
            executable: shell,
            execName: "-" + (shell as NSString).lastPathComponent,
            currentDirectory: FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    func end(_ tab: WorkspaceTab.ID) {
        guard let terminal = terminals.removeValue(forKey: tab) else {
            return
        }

        // The tab is already gone from the state, so its terminal must not report back.
        terminal.processDelegate = nil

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

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        guard let process = terminals[tab]?.process, process.running else {
            return nil
        }

        return ProcessInspector.runningProcess(shell: process.shellPid, descriptor: process.childfd)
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
