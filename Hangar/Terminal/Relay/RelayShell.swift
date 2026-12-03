//
//  RelayShell.swift
//  Hangar
//

import Foundation
import SwiftTerm

/// The shell of a tab behind the relay: a process on a pty, whose output is put into
/// the relay's inbox by the pipe.
///
/// ```
/// shell ──► pty ──► pipe ──► inbox
/// ```
nonisolated struct RelayShell: ShellRunning {
    /// What SwiftTerm tells about the process. The process does not keep it alive,
    /// so this does. It also holds the size the pty gets when the shell starts.
    private let pipe: ShellPipe

    private let pty: ShellPty

    /// How long SwiftTerm goes on reading what a shell that ended has left in its pty,
    /// in seconds. Its own half a second is not enough here: the thread that reads may
    /// be waiting at the inbox for the window to catch up, and what is not read in time
    /// is dropped. The shell is reported as ended once all is read, or after this long.
    private static let drainTimeout: TimeInterval = 5

    /// - Parameter inbox: Where the shell's output and its end are put.
    init(inbox: RelayInbox) {
        let pipe = ShellPipe(inbox: inbox)

        // The output is handed over on the thread that reads the pty, where the inbox
        // may make it wait.
        let process = LocalProcess(delegate: pipe, directDelivery: true)

        process.drainTimeout = Self.drainTimeout

        self.pipe = pipe

        // The relay asks the pty with every read, also while the shell is ending, so
        // it asks through a descriptor that is its own for the question.
        pty = ShellPty(process: process, asksThroughItsOwnDescriptor: true)
    }

    var processes: ShellProcesses? {
        pty.processes
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        pty.process.startProcess(
            executable: executable,
            environment: environment,
            execName: name,
            currentDirectory: directory
        )
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        pty.write(bytes)
    }

    func resize(to size: TerminalSize) {
        // A shell that has not started gets this size when it does.
        pipe.windowSize = size.winsize

        pty.resize(to: size.winsize)
    }

    func end() {
        pty.end()
    }
}
