//
//  SSHConnection.swift
//  Hangar
//

import Foundation

/// The one connection to a machine that every command for its tabs rides, as a gate:
/// whoever needs the machine waits here until the connection is there.
///
/// ```
/// nobody asks ──► one try under way ──► nobody asks
///                  └─ everyone who asks meanwhile waits for it
/// ```
///
/// The first to ask has a try made, and everyone who asks while it is under way waits
/// for that one: a launch that brings back ten tabs on a machine makes one connection
/// and not ten, and a machine that needs a password fails once.
///
/// Nothing is believed for longer than a try. `ssh` ends a connection that was not
/// used for ten minutes, and a network can go: so whoever asks later has it looked at
/// again. A try first asks `ssh` whether the connection it made before is still there,
/// which touches its socket on this Mac alone, and makes one only when it is not.
///
/// A try that fails tells everyone who waited why. A connection that others ride is
/// never ended for it: only a try that had to be cut short may have left something
/// behind, and that is ended.
final class SSHConnection {
    /// How long `ssh` has to make the connection. It gives up on a machine that
    /// does not answer after ten seconds by itself (`SSHCommandLine.connectTimeout`):
    /// this is for one that answers and then says nothing.
    static let openTimeout = Duration.seconds(30)

    /// How long `ssh` has to say whether the connection is there.
    static let checkTimeout = Duration.seconds(5)

    let commands: SSHCommandLine

    private let ssh: any SSHRunning

    /// The try that is under way, which everyone who asks meanwhile waits for.
    private var trying: Task<SessionLaunchError?, Never>?

    /// Whether the last try left a connection, which the next one asks about first.
    private var wasOpen = false

    /// Whether the connection was given up while a try was under way: it is ended
    /// the moment that try is over.
    private var isGivenUp = false

    init(commands: SSHCommandLine, ssh: any SSHRunning) {
        self.commands = commands
        self.ssh = ssh
    }

    /// Waits until the shared connection is there.
    ///
    /// - Returns: `nil` once it is, or why it could not be made.
    func whenOpen() async -> SessionLaunchError? {
        if let trying {
            return await trying.value
        }

        let trying = Task {
            let failure = await open()

            self.trying = nil
            wasOpen = failure == nil

            if isGivenUp {
                // Given up while it was being made: nobody is left to ride it.
                ssh.spawn(commands.close)
                wasOpen = false
            }

            return failure
        }

        self.trying = trying

        return await trying.value
    }

    /// Ends the connection, at once. While it is still being made there is nothing
    /// to end yet, and it is ended the moment it is there.
    func end() {
        guard trying == nil else {
            isGivenUp = true

            return
        }

        wasOpen = false
        ssh.spawn(commands.close)
    }

    /// Sees that the connection is there: the one from before, when `ssh` says it
    /// still is, or one that is made now.
    private func open() async -> SessionLaunchError? {
        guard commands.controlPath.prepareFolder() else {
            return .spawn(reason: String(localized: "The folder for ssh's shared connection is not this user's alone."))
        }

        if wasOpen, await isStillThere() {
            return nil
        }

        do throws(ProcessRunError) {
            let run = try await ssh.run(commands.open, timeout: Self.openTimeout)

            // `ssh` failed by itself: it left nothing behind, and took a socket
            // nobody listened on away. Whatever connection others ride is theirs.
            guard run.status == EXIT_SUCCESS else {
                return .hostNotReached(reason: RemoteStatus.reason(in: String(decoding: run.errors, as: UTF8.self)))
            }

            return nil
        } catch .timedOut {
            // Cut short in the middle: what it may have left is ended.
            ssh.spawn(commands.close)

            return .hostNotReached(reason: String(localized: "ssh did not answer in time"))
        } catch {
            return .hostNotReached(reason: error.message)
        }
    }

    /// Whether `ssh` says that the connection it made before is still there.
    private func isStillThere() async -> Bool {
        let run = try? await ssh.run(commands.check, timeout: Self.checkTimeout)

        return run?.status == EXIT_SUCCESS
    }
}
