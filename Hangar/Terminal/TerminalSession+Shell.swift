//
//  TerminalSession+Shell.swift
//  Hangar
//

import Foundation
import SwiftTerm

// What is asked of the running shell, and what is typed or printed into its terminal.

extension TerminalSession {
    /// The name of a process the shell is running, or `nil` when the shell is idle.
    var runningProcess: String? {
        guard let process = terminal.process, process.running else {
            return nil
        }

        return ProcessInspector.runningProcess(shell: process.shellPid, descriptor: process.childfd)
    }

    /// The program in the terminal's foreground, or `nil` when the shell sits at its prompt.
    var foregroundProgram: RunningProgram? {
        guard let process = terminal.process, process.running else {
            return nil
        }

        return ProcessInspector.foregroundProgram(shell: process.shellPid, descriptor: process.childfd)
    }

    /// The directory the shell is in, or `nil` when that is not known, for example
    /// because the shell has not started yet.
    var currentDirectory: String? {
        guard let process = terminal.process, process.running else {
            return nil
        }

        return ProcessInspector.currentDirectory(of: process.shellPid)
    }

    /// Whether the shell was started and has not ended.
    private var isShellRunning: Bool {
        terminal.process?.running ?? false
    }

    /// Whether the shell runs and has the terminal's foreground: it sits at its prompt
    /// and takes what is typed.
    private var isShellAtPrompt: Bool {
        guard let process = terminal.process, process.running else {
            return false
        }

        return ProcessInspector.isShellInForeground(shell: process.shellPid, descriptor: process.childfd)
    }

    /// Clears the screen and the scrollback. A shell that sits idle at its prompt draws
    /// the prompt again; a full-screen program is left as it is.
    func clear() {
        guard let process = terminal.process, process.running else {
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
        if runningProcess == nil {
            terminal.send(txt: "\u{0C}")
        }
    }

    /// Enters a command in the shell, as if it had been typed and Return pressed, once
    /// the shell shows its first prompt.
    func enter(_ command: String) {
        // SwiftTerm calls this on the thread that reads the shell's output.
        terminal.setProcessOutputHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.firstPrompt.shellPrinted()
            }
        }

        firstPrompt.start { [weak self] in
            self?.enterNow(command)
        }
    }

    /// Types the command, and Return. Return is not reported as pressed: nobody entered
    /// a command at the shell by hand.
    ///
    /// The command is dropped when the person has typed in the tab, because it would
    /// be joined to what they typed, and when a program the shell started has the
    /// terminal, because it would go to that program. What the command was for is still
    /// with the tab, and is tried again at the next launch.
    private func enterNow(_ command: String) {
        terminal.setProcessOutputHandler(nil)

        guard !keyWasPressed, isShellAtPrompt else {
            return
        }

        terminal.send(txt: command + "\r")
    }

    /// Says in the terminal that its shell ended right after it started. The terminal
    /// stays, with what the shell printed above the message.
    func showExitMessage(code: Int32?) {
        var message = String(localized: "The shell ended right after it started.")

        if let code {
            message = String(localized: "The shell ended right after it started, with exit code \(code).")
        }

        let advice = String(localized: "This tab stays open so that you can read what it printed. Close it when you are done.")

        terminal.feed(text: "\r\n\(message)\r\n\(advice)\r\n")
    }

    /// Reports that a command was entered, a moment from now, with where the shell is
    /// by then: the command may have been a `cd`. A shell that cannot tell where it is
    /// is reported all the same, without a directory.
    ///
    /// Return in a terminal whose shell has ended enters nothing, and is not reported.
    func reportCommandSoon() {
        afterReturn.schedule(tab) { [weak self] in
            guard let self, isShellRunning else {
                return
            }

            forgetProgramThatIsGone()

            onEvent(tab, .commandEntered(directory: currentDirectory))
        }
    }

    /// Drops what a program reported about itself, once the shell is back at its prompt.
    ///
    /// A program that exits withdraws its status itself. One that was killed says nothing
    /// more, and its last report would mark the tab for as long as the tab is open.
    ///
    /// Only the terminal's foreground counts. A job the shell runs in the background is
    /// not the program that reported, so it must not keep the marks.
    private func forgetProgramThatIsGone() {
        guard !terminal.programStatusRecords.isEmpty, isShellAtPrompt else {
            return
        }

        terminal.clearProgramStatus()
    }
}
