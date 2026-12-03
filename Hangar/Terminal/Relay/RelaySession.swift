//
//  RelaySession.swift
//  Hangar
//

import Foundation
import SwiftTerm

/// The session side of a tab behind the relay, inside the app: the shell's process and
/// its pty, the inbox, and the relay with its headless terminal.
///
/// ```
/// shell ──► pty ──► pipe ──► inbox ──► relay (headless terminal) ──► outputs
///   ▲                                    │ answers
///   └──────────── write ◄────────────────┘
/// ```
///
/// Whoever holds this calls it from one place at a time. What it is made of crosses to
/// other threads by itself: the pipe is called on SwiftTerm's threads, and the relay
/// runs in a task of its own until the inbox is closed.
///
/// `Sendable`: everything it holds is, and is never replaced.
nonisolated final class RelaySession: Sendable {
    /// What the window gets, in the order it happened. One reader takes it.
    let outputs: AsyncStream<RelayOutput>

    private let inbox: RelayInbox
    private let pipe: ShellPipe
    private let pty: ShellPty

    /// How long SwiftTerm goes on reading what a shell that ended has left in its pty,
    /// in seconds. Its own half a second is not enough here: the thread that reads may
    /// be waiting at the inbox for the window to catch up, and what is not read in time
    /// is dropped. The shell is reported as ended once all is read, or after this long.
    private static let drainTimeout: TimeInterval = 5

    /// - Parameters:
    ///   - inbox: Where the shell's output is put. A test hands in its own, and puts
    ///     in what a shell would print.
    ///   - processes: Asks what the shell is to the system, in place of asking the
    ///     pty: a test plays the shell with it.
    init(inbox: RelayInbox = RelayInbox(), processes: (@Sendable () -> ShellProcesses?)? = nil) {
        let pipe = ShellPipe(inbox: inbox)

        // The output is handed over on the thread that reads the pty, where the inbox
        // may make it wait.
        let process = LocalProcess(delegate: pipe, directDelivery: true)

        process.drainTimeout = Self.drainTimeout

        let pty = ShellPty(process: process)
        let (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)
        let relay = TerminalRelay()

        self.inbox = inbox
        self.pipe = pipe
        self.pty = pty
        self.outputs = outputs

        // The pty is asked in the relay's actor, where it is asked with each piece of
        // news of the shell, in order with the output.
        let processes = processes ?? { pty.processes }

        Task {
            await relay.run(inbox, processes: processes) { answers in
                pty.write(answers[...])
            } emit: { output in
                continuation.yield(output)
            }

            continuation.finish()
        }
    }

    deinit {
        // Ends the relay's task, should the tab go without `close`.
        inbox.close()
    }

    var isRunning: Bool {
        pty.isRunning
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

        // A shell that prints nothing at first has a process all the same, which the
        // window is told now and not with the first prompt.
        inbox.put(.shellStarted)
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        pty.write(bytes)
    }

    func resize(to size: TerminalSize) {
        // A shell that has not started gets this size when it does.
        pipe.windowSize = size.winsize

        inbox.put(.windowResized(size))
        pty.resize(to: size.winsize)
    }

    func restyle(_ colors: WindowColors) {
        inbox.put(.windowRestyled(colors))
    }

    func attach() {
        inbox.put(.windowAttached)
    }

    func detach() {
        inbox.put(.windowDetached)
    }

    func show(_ bytes: [UInt8]) {
        inbox.put(.appPrinted(bytes))
    }

    func clearProgramStatus() {
        inbox.put(.programStatusCleared)
    }

    /// The window has shown this many bytes of what the shell printed.
    func giveBack(_ bytes: Int) {
        inbox.giveBack(bytes)
    }

    /// Ends the shell and what runs in it, as closing a terminal window does.
    func terminate() {
        pty.end()
    }

    /// Nothing more comes out, and `outputs` ends. The shell is not ended by this.
    func close() {
        inbox.close()
    }
}
