//
//  ShellPty.swift
//  Hangar
//

import Foundation
import SwiftTerm

/// A shell's process and its pty, with what is asked of them from more than one place:
/// where what is typed is written and the shell is ended, which is the main actor for a
/// tab whose view runs its shell and the session's server for a tab on the relay, and
/// the relay's actor, where the headless terminal's answers are written and the
/// shell's processes are looked at.
///
/// `@unchecked Sendable`: SwiftTerm does not mark `LocalProcess` as `Sendable`, but
/// everything used here reads its state under a lock, and `send(data:)` hands the bytes
/// to a serial queue (`LocalProcess.swift` 235–242, 382–435 and 808–814 at `6d86d9f`).
/// SwiftTerm's own views call it from the thread that reads the output and from the main
/// thread alike. Each write is written whole. Two at the same moment are written in
/// either order, as an answer and a key pressed at the same moment always were.
public nonisolated struct ShellPty: @unchecked Sendable {
    let process: LocalProcess

    /// Whether the pty is asked what has its foreground through a descriptor taken
    /// for that one question, and closed after it.
    ///
    /// The process's own descriptor is a number that is free again once the shell
    /// ended, and may by then be another file's (`LocalProcess.swift` 229–234 at
    /// `6d86d9f`). The relay asks with every read, also around the end of the
    /// shell, so it asks this way. A tab whose view runs its shell asks when the
    /// person does something, as it always has, and keeps the plain descriptor.
    var asksThroughItsOwnDescriptor = false

    /// A pty over the process, which is asked about its foreground through its own descriptor or not.
    public init(process: LocalProcess, asksThroughItsOwnDescriptor: Bool = false) {
        self.process = process
        self.asksThroughItsOwnDescriptor = asksThroughItsOwnDescriptor
    }

    /// How long a shell has to exit after the hangup before it is killed.
    private static let hangUpGrace = Duration.seconds(3)

    /// Whether the shell was started and has not ended.
    public var isRunning: Bool {
        process.running
    }

    /// What the shell is to the system, or `nil` while it is not running.
    public var processes: ShellProcesses? {
        guard process.running else {
            return nil
        }

        return ShellProcesses(shell: process.shellPid, foreground: foregroundGroup)
    }

    /// The process group in the foreground of the pty, or -1 when the system will
    /// not say or there is no pty to ask.
    private var foregroundGroup: pid_t {
        guard asksThroughItsOwnDescriptor else {
            return tcgetpgrp(process.childfd)
        }

        // A duplicate is made under the lock that also retires the descriptor, so it
        // is never one of a number that was given away. It is closed at once: while
        // it is open the pty is, and a shell that ended would get no hangup.
        guard case .success(let descriptor?) = process.duplicatePrimaryDescriptor() else {
            return -1
        }

        defer {
            close(descriptor)
        }

        return tcgetpgrp(descriptor)
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        process.send(data: bytes)
    }

    /// Tells the pty the size of the terminal. Nothing happens while no shell runs.
    func resize(to size: winsize) {
        var size = size

        _ = process.updateWindowSize(&size)
    }

    /// Ends the shell and what runs in it, as closing a terminal window does: a hangup,
    /// and then SIGTERM for the shell.
    public func end() {
        hangUp()
        process.terminate()
    }

    /// SIGTERM alone is not enough, because an interactive shell ignores it. Without a
    /// hangup the shell would live until its pty is closed, which is when the last
    /// thing that holds the process lets go of it.
    private func hangUp() {
        // The shell's id is zero for a moment after it ended, and a signal to process
        // group zero would go to the app itself.
        guard let processes, processes.shell > 0 else {
            return
        }

        // A program the shell started, such as an editor, has a process group of its own.
        if processes.foreground > 0, processes.foreground != processes.shell {
            killpg(processes.foreground, SIGHUP)
        }

        // The shell leads its own process group, which also holds what it started
        // without job control. It passes the hangup on to its jobs before it exits.
        killpg(processes.shell, SIGHUP)

        // A shell that traps the hangup is killed. Once the process is gone, it has
        // exited or its pty is closed already.
        Task { [weak process] in
            try? await Task.sleep(for: Self.hangUpGrace)

            guard let process, process.running, process.shellPid > 0 else {
                return
            }

            kill(process.shellPid, SIGKILL)
        }
    }
}
