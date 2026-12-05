//
//  SSHConnection.swift
//  Hangar
//

import Foundation

/// The one connection to a machine that every command for its tabs rides, as a gate:
/// whoever needs the machine waits here until the connection is there.
///
/// ```
/// closed ──► opening ──► open
///    ▲          │          │
///    └──────────┴──────────┘   ssh failed
/// ```
///
/// The first to ask has `ssh` make the connection, once, and everyone who asks
/// meanwhile waits for that one try: a launch that brings back ten tabs on a machine
/// makes one connection and not ten, and a machine that needs a password fails once.
/// When the try fails, everyone who waited is told why, what may be left of a
/// connection is dropped, and the next to ask tries again.
final class SSHConnection {
    private enum Phase {
        case closed
        case opening(Task<SessionLaunchError?, Never>)
        case open
    }

    /// How long `ssh` has to make the connection. It gives up on a machine that
    /// does not answer after ten seconds by itself (`SSHCommandLine.connectTimeout`):
    /// this is for one that answers and then says nothing.
    static let openTimeout = Duration.seconds(30)

    let commands: SSHCommandLine

    private let ssh: any SSHRunning
    private var phase = Phase.closed

    init(commands: SSHCommandLine, ssh: any SSHRunning) {
        self.commands = commands
        self.ssh = ssh
    }

    /// Waits until the shared connection is there.
    ///
    /// - Returns: `nil` once it is, or why it could not be made.
    func whenOpen() async -> SessionLaunchError? {
        switch phase {
        case .open:
            return nil

        case .opening(let opening):
            return await opening.value

        case .closed:
            let opening = Task {
                await open()
            }

            phase = .opening(opening)

            return await opening.value
        }
    }

    /// The connection is not to be counted on any more: a command that rode it
    /// found `ssh` failing. The next to ask has it made again, which finds it there
    /// when it was not the connection that failed.
    func reset() {
        guard case .open = phase else {
            return
        }

        phase = .closed
    }

    private func open() async -> SessionLaunchError? {
        guard commands.controlPath.prepareFolder() else {
            phase = .closed

            return .spawn(reason: String(localized: "The folder for ssh's shared connection is not this user's alone."))
        }

        let failure: SessionLaunchError?

        do throws(ProcessRunError) {
            let run = try await ssh.run(commands.open, timeout: Self.openTimeout)

            failure = run.status == EXIT_SUCCESS
                ? nil
                : .hostNotReached(reason: RemoteStatus.reason(in: String(decoding: run.errors, as: UTF8.self)))
        } catch {
            failure = .hostNotReached(reason: error == .timedOut ? String(localized: "ssh did not answer in time") : error.message)
        }

        guard failure == nil else {
            // What a try that failed, or one that was ended, may have left behind.
            ssh.spawn(commands.close)

            phase = .closed

            return failure
        }

        phase = .open

        return nil
    }
}
