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
/// That question is answered on this Mac, and says nothing of the network. A
/// connection whose network is gone is still there to `ssh`, and everything that
/// rides it waits in vain. So whoever got no answer over it says so (`doubt`), and
/// the next try does not ask: it has `ssh` run a command through the connection,
/// which a dead one does not answer, and what does not answer in time is ended.
///
/// A try that fails by itself tells everyone who waited why, and ends nothing: a
/// connection that others ride is theirs. Only a try that had to be cut short ends
/// what it may have left, which is also how a connection that is there and dead goes.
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
    /// the moment that try is over, unless somebody asked for it again meanwhile.
    private var isGivenUp = false

    /// Whether something that rode the connection got no answer: the next try does
    /// not take `ssh`'s word that the connection is there.
    private var isDoubted = false

    init(commands: SSHCommandLine, ssh: any SSHRunning) {
        self.commands = commands
        self.ssh = ssh
    }

    /// Waits until the shared connection is there.
    ///
    /// - Returns: `nil` once it is, or why it could not be made.
    func whenOpen() async -> SessionLaunchError? {
        // Asked for again: what was given up while it is being made is wanted after all.
        isGivenUp = false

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

    /// Something that rode the connection got no answer: the next try has it made
    /// anew, through a command that a dead connection does not answer.
    func doubt() {
        isDoubted = true
    }

    /// Ends the connection, at once. While it is still being made there is nothing
    /// to end yet, and it is ended the moment it is there, unless it is asked for
    /// again before that.
    func end() {
        guard trying == nil else {
            isGivenUp = true

            return
        }

        wasOpen = false
        ssh.spawn(commands.close)
    }

    /// Ends the connection as the app quits, whatever it is doing: `ssh` is told
    /// to end what listens on its socket, which does nothing when no connection is
    /// there, and a try under way is cut short, which kills the `ssh` it waits for.
    /// The app is gone a moment later: nothing is waited for.
    func endNow() {
        isGivenUp = true
        wasOpen = false
        trying?.cancel()
        ssh.spawn(commands.close)
    }

    /// Sees that the connection is there: the one from before, when `ssh` says it
    /// still is, or one that is made now.
    private func open() async -> SessionLaunchError? {
        guard commands.controlPath.prepareFolder() else {
            return .spawn(reason: String(localized: "The folder for ssh's shared connection is not this user's alone."))
        }

        // Asked about on this Mac, unless it is in doubt: then only a command that
        // goes through it tells.
        let isTrusted = wasOpen && !isDoubted

        isDoubted = false

        if isTrusted, await isStillThere() {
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
            // Cut short in the middle: what it may have left is ended, and so is a
            // connection that was there and did not answer.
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
