//
//  TerminalSession+Shell.swift
//  Hangar
//

import Foundation
import HangarRelay

// What is asked of the running shell, and what is typed or printed into its terminal.

extension TerminalSession {
    /// The name of a process the shell is running, or `nil` when the shell is idle.
    ///
    /// Of a shell on another machine no name is known: this Mac's system is not
    /// asked about that machine's processes. What its session says is whether a
    /// program has the terminal's foreground, which is told as such, without a name.
    /// A job in the background there is not seen (#19, #60).
    var runningProcess: String? {
        guard shell.isOnThisMac else {
            return isProgramInForeground ? String(localized: "a program on the remote machine") : nil
        }

        return shell.localProcesses.flatMap(ProcessInspector.runningProcess(of:))
    }

    /// The program in the terminal's foreground, or `nil` when the shell sits at its
    /// prompt, and always for a shell on another machine.
    var foregroundProgram: RunningProgram? {
        shell.localProcesses.flatMap(ProcessInspector.foregroundProgram(of:))
    }

    /// The directory the shell is in, or `nil` when that is not known: the shell has
    /// not started yet, or runs on another machine.
    var currentDirectory: String? {
        guard let processes = shell.localProcesses else {
            return nil
        }

        return ProcessInspector.currentDirectory(of: processes.shell)
    }

    /// Whether the shell runs and something else has the terminal's foreground, as
    /// the shell's side says it, on whichever machine that is.
    private var isProgramInForeground: Bool {
        guard let processes = shell.processes, processes.shell > 0 else {
            return false
        }

        return !processes.isShellInForeground
    }

    /// Whether the shell runs and has the terminal's foreground: it sits at its prompt
    /// and takes what is typed.
    private var isShellAtPrompt: Bool {
        shell.processes?.isShellInForeground ?? false
    }

    /// Clears the screen and the scrollback. A shell that sits idle at its prompt draws
    /// the prompt again; a full-screen program is left as it is.
    func clear() {
        guard shell.isRunning else {
            return
        }

        // A full-screen program, such as an editor, draws on a screen of its own and does
        // not know when it is wiped. Clearing it would leave a blank window.
        guard !shell.isShowingAlternateScreen else {
            return
        }

        // Erase the screen, erase the scrollback, and put the cursor at the top.
        shell.show("\u{1B}[2J\u{1B}[3J\u{1B}[H")

        // The prompt was erased with the rest. An idle shell draws it again when it is
        // sent a form feed, which is Ctrl+L. A running program would get the form feed
        // as input, so it is sent nothing.
        if runningProcess == nil {
            shell.type("\u{0C}")
        }
    }

    /// Enters a command in the shell, as if it had been typed and Return pressed, once
    /// the shell shows its first prompt.
    func enter(_ command: String) {
        shell.whenShellPrints { [weak self] in
            self?.firstPrompt.shellPrinted()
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
        shell.whenShellPrints(nil)

        guard !keyWasPressed, isShellAtPrompt else {
            return
        }

        shell.type(command + "\r")
    }

    /// Says in the terminal that its shell ended right after it started. The terminal
    /// stays, with what the shell printed above the message.
    func showExitMessage(code: Int32?) {
        var message = String(localized: "The shell ended right after it started.")

        if let code {
            message = String(localized: "The shell ended right after it started, with exit code \(code).")
        }

        let advice = String(localized: "This tab stays open so that you can read what it printed. Close it when you are done.")

        shell.show("\r\n\(message)\r\n\(advice)\r\n")
    }

    /// Reports that a command was entered, a moment from now, with where the shell is
    /// by then: the command may have been a `cd`. A shell that cannot tell where it is
    /// is reported all the same, without a directory.
    ///
    /// Return in a terminal whose shell has ended enters nothing, and is not reported.
    func reportCommandSoon() {
        afterReturn.schedule(tab) { [weak self] in
            guard let self, shell.isRunning else {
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
        guard shell.hasProgramStatus, isShellAtPrompt else {
            return
        }

        shell.clearProgramStatus()
    }
}
