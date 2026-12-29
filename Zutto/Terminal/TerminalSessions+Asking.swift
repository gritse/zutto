//
//  TerminalSessions+Asking.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

// What is asked of the session a tab has, and what is done in its terminal: each is
// handed on to that session. A tab without a session is asked nothing, and answers
// as one in which nothing runs.

extension TerminalSessions {
    /// Gives the tab's terminal the keyboard. A tab whose terminal is not in the window,
    /// a pane that shows a note or whose view has not landed yet, takes it from the
    /// terminal that has it, so that nothing typed goes to another pane; its view
    /// takes it when it lands (`TabTerminal.takesKeyboardOnArrival`).
    func focus(_ tab: WorkspaceTab.ID) {
        if let terminal = sessions[tab]?.terminal, terminal.window != nil {
            sessions[tab]?.focus()

            return
        }

        for session in sessions.values {
            if let terminal = session.terminal, let window = terminal.window, window.firstResponder === terminal {
                window.makeFirstResponder(nil)
            }
        }
    }

    func refuseTyping(in tab: WorkspaceTab.ID) {
        sessions[tab]?.relayed?.refusesTyping = true
    }

    func takeTyping(in tab: WorkspaceTab.ID) {
        sessions[tab]?.relayed?.refusesTyping = false
    }

    func clear(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.clear()
    }

    func showContextMenu(of tab: WorkspaceTab.ID) {
        sessions[tab]?.terminal?.showContextMenu()
    }

    func search(
        for text: String,
        isCaseSensitive: Bool,
        _ direction: SearchDirection,
        in tab: WorkspaceTab.ID
    ) -> SearchMatches {
        sessions[tab]?.search(for: text, isCaseSensitive: isCaseSensitive, direction) ?? SearchMatches(index: 0, total: 0)
    }

    func clearSearch(in tab: WorkspaceTab.ID) {
        sessions[tab]?.clearSearch()
    }

    func selectedText(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.selectedText
    }

    func enter(_ command: String, in tab: WorkspaceTab.ID) {
        sessions[tab]?.enter(command)
    }

    func paste(_ text: String, in tab: WorkspaceTab.ID) -> Bool {
        guard let terminal = sessions[tab]?.terminal else {
            return false
        }

        terminal.pasteText(text)

        return true
    }

    /// Through the shell, which takes it through its view when it has one, and
    /// straight to its session otherwise: a reply to a program also reaches a tab
    /// whose view is gone.
    func type(_ text: String, in tab: WorkspaceTab.ID) {
        sessions[tab]?.shell.type(text)
    }

    func terminalForeground(in tab: WorkspaceTab.ID) -> TerminalForeground? {
        guard let processes = sessions[tab]?.shell.processes, processes.shell > 0 else {
            return nil
        }

        return processes.isShellInForeground ? .shell : .program(processes.foreground)
    }

    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?) {
        sessions[tab]?.showExitMessage(code: code)
    }

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.runningProcess
    }

    func foregroundProgram(in tab: WorkspaceTab.ID) -> RunningProgram? {
        sessions[tab]?.foregroundProgram
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.currentDirectory
    }

    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)? {
        sessions[tab]?.terminal
    }
}
