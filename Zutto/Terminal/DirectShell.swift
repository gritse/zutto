//
//  DirectShell.swift
//  Zutto
//

import SwiftTerm
import ZuttoRelay

/// The shell of a tab without the relay: the terminal view runs it itself, reads its
/// output on a thread of SwiftTerm's, and answers every question programs ask.
final class DirectShell: TabShell, LocalProcessTerminalViewDelegate {
    private let terminal: ZuttoTerminalView

    var onTitle: (String) -> Void = { _ in }
    var onProgramStatus: (ProgramStatus?) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }

    init(terminal: ZuttoTerminalView) {
        self.terminal = terminal

        terminal.processDelegate = self
    }

    /// The view's process, which is there before the shell is started.
    private var pty: ShellPty? {
        guard let process = terminal.process else {
            return nil
        }

        return ShellPty(process: process)
    }

    var isRunning: Bool {
        pty?.isRunning ?? false
    }

    var processes: ShellProcesses? {
        pty?.processes
    }

    /// The view runs the shell itself, here.
    var isOnThisMac: Bool {
        true
    }

    var isShowingAlternateScreen: Bool {
        terminal.terminalInputStateSnapshot()?.isAlternateBuffer != false
    }

    var hasProgramStatus: Bool {
        !terminal.programStatusRecords.isEmpty
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        InheritedDescriptors.closeAllOnExec()

        terminal.startProcess(
            executable: executable,
            environment: environment,
            execName: name,
            currentDirectory: directory
        )
    }

    func whenShellPrints(_ handler: (@MainActor @Sendable () -> Void)?) {
        guard let handler else {
            terminal.setProcessOutputHandler(nil)
            return
        }

        // SwiftTerm calls this on the thread that reads the shell's output.
        terminal.setProcessOutputHandler {
            Task { @MainActor in
                handler()
            }
        }
    }

    func type(_ text: String) {
        terminal.send(txt: text)
    }

    func show(_ text: String) {
        terminal.feed(text: text)
    }

    func clearProgramStatus() {
        terminal.clearProgramStatus()
    }

    func stopReporting() {
        terminal.processDelegate = nil
        terminal.setProcessOutputHandler(nil)
    }

    func terminate() {
        pty?.end()
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        onTitle(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        onProgramStatus(ProgramStatus(records))
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        onExit(exitCode)
    }
}
