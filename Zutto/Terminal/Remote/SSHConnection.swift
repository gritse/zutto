//
//  SSHConnection.swift
//  Zutto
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
/// rides it waits in vain. So whoever got no answer over it says so, in one of two
/// words:
///
/// - `doubt`: it may be dead. The next try has `ssh` run a command through it and
///   nothing else (`SSHCommandLine.prove`), which a live one answers in a round trip
///   and a dead one does not. One that does not answer in time (`proofTimeout`) is
///   ended, and the same try makes another, as it does when the connection went
///   meanwhile.
/// - `replace`: it is dead, as after this Mac slept and nothing came over it any more.
///   Nothing is proven, which would only wait for what does not come: the next try
///   ends it and makes another. A try under way is cut short and made anew, and
///   everyone who waits for it gets what the new one comes to.
///
/// A connection is over before another is made in its place (`endWhatIsThere`): an
/// `ssh` that finds the old one's socket rides it into its end.
///
/// A try that fails by itself tells everyone who waited why, and ends nothing: a
/// connection that others ride is theirs. Only a try that had to be cut short ends
/// what it may have left.
final class SSHConnection {
    /// How long `ssh` has to make the connection. It gives up on a machine that
    /// does not answer after ten seconds by itself (`SSHCommandLine.connectTimeout`):
    /// this is for one that answers and then says nothing.
    static let openTimeout = Duration.seconds(30)

    /// How long `ssh` has to say whether the connection is there.
    static let checkTimeout = Duration.seconds(5)

    /// How long a connection in doubt has to answer a command that goes through it: a
    /// live one takes a round trip, and only a slow line needs more than a moment.
    static let proofTimeout = Duration.seconds(10)

    /// How long a connection that is ended has to be gone, asked every `endingLook`,
    /// before the process that keeps it is killed.
    static let endingTimeout = Duration.seconds(2)
    static let endingLook = Duration.milliseconds(50)

    let commands: SSHCommandLine

    /// How many connections were made here: which one there is now. The same number
    /// says that it is the one from before, with everything that rode it.
    private(set) var made = 0

    private let ssh: any SSHRunning

    /// The `ssh` that keeps the connection there is now, by its process id, once it said
    /// so itself (`SSHCommandLine.keeper`). The system would name the one that made the
    /// socket, which ended when the connection was there.
    private var keeper: Int32?

    /// The try that is under way, which everyone who asks meanwhile waits for.
    private var trying: Task<SessionLaunchError?, Never>?

    /// What the try under way does now, which is cut short when the connection is to
    /// be replaced (`replace`), and then begun again.
    private var attempt: Task<SessionLaunchError?, Never>?

    /// Whether the last try left a connection, which the next one asks about first.
    private var wasOpen = false

    /// Whether the connection was given up while a try was under way: it is ended
    /// the moment that try is over, unless somebody asked for it again meanwhile.
    private var isGivenUp = false

    /// Whether something that rode the connection got no answer: the next try does
    /// not take `ssh`'s word that the connection is there.
    private var isDoubted = false

    /// Whether the connection is dead: the next try ends what is there and makes
    /// another, asking nothing first.
    private var isDead = false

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
            var failure: SessionLaunchError?

            // Again when the connection was found dead meanwhile, for the same who wait,
            // but not when nobody wants it any more.
            repeat {
                // The app quit before the try began: no `ssh` is left behind.
                guard !Task.isCancelled else {
                    failure = .hostNotReached(reason: ProcessRunError.cancelled.message)

                    break
                }

                let attempt = Task {
                    await open()
                }

                self.attempt = attempt
                failure = await attempt.value
            } while isDead && !isGivenUp

            attempt = nil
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

    /// Something that rode the connection got no answer: the next try has it proven,
    /// through a command that a dead connection does not answer, and replaced when it
    /// does not.
    func doubt() {
        isDoubted = true
    }

    /// The connection is dead: the next try ends it and makes another. A try under way
    /// began on the dead one, or on a network that went, and is begun again at once.
    /// Without a try nothing is ended yet: whoever needs the machine asks a moment
    /// later, and a connection nobody asks for ends by itself.
    func replace() {
        isDead = true
        attempt?.cancel()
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
        attempt?.cancel()
        ssh.spawn(commands.close)
    }

    /// Sees that the connection is there: the one from before, when `ssh` says it
    /// still is and it answers where it was in doubt, or one that is made now.
    private func open() async -> SessionLaunchError? {
        guard commands.controlPath.prepareFolder() else {
            isDead = false

            return .spawn(reason: String(localized: "The folder for ssh's shared connection is not this user's alone."))
        }

        let wasDead = isDead
        let wasDoubted = isDoubted

        isDead = false
        isDoubted = false

        if wasDead {
            await endWhatIsThere()

            return await make()
        }

        // Asked about on this Mac. One that is there and in doubt has to answer, too.
        guard wasOpen, await isStillThere() else {
            return await make()
        }

        guard wasDoubted else {
            return nil
        }

        do throws(ProcessRunError) {
            // Without an answer the connection went, before the proof or in its middle.
            // One that others ride all the same is found by the `ssh` that would make
            // another, and nothing of it is ended.
            guard saysTheMachineAnswered(try await ssh.run(commands.prove, timeout: Self.proofTimeout)) else {
                return await make()
            }

            return nil
        } catch .timedOut {
            await endWhatIsThere()

            return await make()
        } catch {
            return .hostNotReached(reason: error.message)
        }
    }

    /// Whether what came of the proof is the machine's word: how the command ended there,
    /// or that it takes no further session, which it says over a connection that is well.
    private func saysTheMachineAnswered(_ run: ProcessRun) -> Bool {
        run.status != RemoteStatus.sshFailed || RemoteStatus.isSessionRefused(String(decoding: run.errors, as: UTF8.self))
    }

    /// Makes the connection, or finds one there that nothing here made, as by the
    /// person's login.
    private func make() async -> SessionLaunchError? {
        // Cut short meanwhile, as when the app quits: no `ssh` is started for it.
        guard !Task.isCancelled else {
            return .hostNotReached(reason: ProcessRunError.cancelled.message)
        }

        do throws(ProcessRunError) {
            let failure = failure(of: try await ssh.run(commands.open, timeout: Self.openTimeout))

            if failure == nil {
                made += 1
                keeper = nil

                // A doubt that came meanwhile is about the one before, whose riders
                // say how they ended only now.
                isDoubted = false
            }

            return failure
        } catch .timedOut {
            // Cut short in the middle: what it may have left is ended.
            ssh.spawn(commands.close)

            return .hostNotReached(reason: String(localized: "ssh did not answer in time"))
        } catch {
            return .hostNotReached(reason: error.message)
        }
    }

    /// Why an `ssh` that ended by itself did not reach the machine, or `nil` when it
    /// did. One that failed left nothing behind, and took a socket nobody listened on
    /// away. Whatever connection others ride is theirs.
    private func failure(of run: ProcessRun) -> SessionLaunchError? {
        guard run.status == EXIT_SUCCESS else {
            return .hostNotReached(reason: RemoteStatus.reason(in: String(decoding: run.errors, as: UTF8.self)))
        }

        return nil
    }

    /// Whether `ssh` says that the connection it made before is still there.
    private func isStillThere() async -> Bool {
        await (try? isThere(within: Self.checkTimeout)) ?? false
    }

    /// Asks `ssh` on this Mac whether the connection is there, which says who keeps it.
    private func isThere(within timeout: Duration) async throws(ProcessRunError) -> Bool {
        let run = try await ssh.run(commands.check, timeout: timeout)

        guard run.status == EXIT_SUCCESS else {
            return false
        }

        keeper = SSHCommandLine.keeper(in: String(decoding: run.errors, as: UTF8.self)) ?? keeper

        return true
    }

    /// Ends the connection that is there, if one is, and returns once it is gone: `ssh`
    /// answers before it took its socket away, and one started meanwhile would ride a
    /// connection that ends. One that is not gone in time, or does not even answer on
    /// this Mac, is killed: left alone, it would take the next one's socket, which has
    /// the same path, away once it ends after all. Nobody knows who it is when it hangs
    /// before anybody asked `ssh` for it. Its socket is taken away all the same.
    private func endWhatIsThere() async {
        let deadline = ContinuousClock.now + Self.endingTimeout

        _ = try? await ssh.run(commands.close, timeout: Self.endingTimeout)

        while !Task.isCancelled {
            do throws(ProcessRunError) {
                guard try await isThere(within: Self.endingTimeout) else {
                    return
                }
            } catch .timedOut {
                break
            } catch {
                return
            }

            guard ContinuousClock.now < deadline else {
                break
            }

            try? await Task.sleep(for: Self.endingLook)
        }

        guard !Task.isCancelled else {
            return
        }

        if let keeper {
            ssh.kill(keeper)
        }

        commands.controlPath.removeSocket()
    }
}
