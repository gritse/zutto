//
//  CatalogHandler+Waking.swift
//  Zutto
//

import os
import ZuttoProtocol

// What the handler does once this Mac slept, for a machine whose times have it look
// (`WakeCheck`): the connection may not have survived, and nothing says so.
//
//     woke ──► a ping ──(its answer)──► the connection is there
//                │  ▲
//                │  └─(another line: the wait begins anew, and a suspicion is unfounded)
//                ├──(nothing for a second)──► suspected: the machine's tabs wait
//                └──(nothing for three)──► given up as dead, and made anew at once

extension CatalogHandler {
    /// The look at a connection after a sleep.
    struct Check {
        /// The id of its `ping`, whose answer alone ends it well: another line may have
        /// come before the sleep, and have waited on this Mac to be read.
        var ping: Int

        /// For how long its answer was waited for when the last line came, and when that
        /// was. Lines that are not its answer have that waited for anew, but not for longer
        /// in all than any answer may take (`Times.longestAnswer`).
        var waited = Duration.zero
        var last: ContinuousClock.Instant

        /// Whether the system told of the wake, and not only a wait that overslept, which
        /// an app that stood still for a moment has too.
        var isToldOfTheWake: Bool

        /// Whether nothing came for so long that the machine's tabs were told to wait.
        var isSuspected: Bool

        /// The wait for a line.
        var waiting: Task<Void, Never>
    }

    /// This Mac woke from sleep: a connection that looks open is asked at once
    /// whether it still is, with the next `ping`, or with a look at it of its own for a
    /// machine whose times have one. A look under way, begun as the handler noticed the
    /// sleep by itself, goes on.
    ///
    /// A connection that was being made since before the sleep hangs on what the sleep
    /// took away, and is made anew. One that was begun after it goes on: it is no older
    /// than the notice is late.
    func wake() {
        heard = timing.now - (times.heartbeat ?? .zero)

        guard let limits = times.wakeCheck else {
            return
        }

        if isFollowing, check == nil {
            beginCheck(within: limits, isToldOfTheWake: true)
        } else if let tryingSince, tryingSince + limits.oversleep < timing.now {
            tryAnew()
        }

        check?.isToldOfTheWake = true
    }

    /// Looks whether the connection is there, from now on: a `ping` goes out, also while
    /// a request is on its way, and nothing that was sent before counts as late for the
    /// sleep.
    func beginCheck(within limits: WakeCheck, isToldOfTheWake: Bool) {
        guard isFollowing, !gaveUp else {
            return
        }

        let now = timing.now

        pingSentAt = nil
        sentAt = sentAt.mapValues { _ in now }
        checkedAt = now

        let ping = CatalogOwnID.firstCheck - checks

        checks += 1
        logger.notice("This Mac slept, or the app stood still: the connection to \"\(self.machine.remoteName ?? "this Mac", privacy: .public)\" is looked at")
        check?.waiting.cancel()
        check = Check(
            ping: ping,
            last: now,
            isToldOfTheWake: isToldOfTheWake || check?.isToldOfTheWake == true,
            isSuspected: check?.isSuspected ?? false,
            waiting: waitForALine(within: limits)
        )
        agent.send(.ping(id: ping))
    }

    /// Whether a reply is to the `ping` of a look, this one or one before it: of the ids
    /// that were sent, and no other below 1, which are other askers' (`CatalogOwnID`).
    func isOfACheck(_ reply: CatalogReply) -> Bool {
        guard let id = reply.id else {
            return false
        }

        return id <= CatalogOwnID.firstCheck && id > CatalogOwnID.firstCheck - checks
    }

    /// Something came over the connection while it is looked at. Its own answer ends the
    /// look, which is always said, as the short waits for a network that is not back yet
    /// end with it. Any other line takes a suspicion back, and has the answer waited for
    /// anew: until it took as long as no answer may, whatever arrived meanwhile. The
    /// agent hangs on something then, and tells its events all the same, and what was
    /// asked of it would never be late while the look goes on.
    func tellTheCheck(of line: AgentLine) {
        guard let check, let limits = times.wakeCheck else {
            return
        }

        // Why it ended is no line of the agent's.
        if case .ended = line {
            return
        }

        check.waiting.cancel()

        if case .reply(let reply) = line, reply.id == check.ping {
            self.check = nil
            sayItIsReached(isSameConnection: true)

            return
        }

        // No wait for a line is longer than this: the rest is time the Mac slept again.
        let now = timing.now
        let waited = check.waited + min(now - check.last, limits.answer)

        guard waited <= times.longestAnswer else {
            if !check.isSuspected {
                sayItIsSuspected()
            }

            giveUp(asDead: false)

            return
        }

        self.check?.waited = waited
        self.check?.last = now
        self.check?.isSuspected = false
        self.check?.waiting = waitForALine(within: limits)

        if check.isSuspected {
            sayItIsReached(isSameConnection: true)
        }
    }

    /// Nothing comes over the connection: the machine's tabs wait.
    func sayItIsSuspected() {
        logger.notice("Nothing comes from \"\(self.machine.remoteName ?? "this Mac", privacy: .public)\": its tabs wait")
        onAction(.suspected(machine))
    }

    /// The machine is there, whatever its agent does: its tabs do not wait for that.
    func sayItIsReached(isSameConnection: Bool) {
        logger.notice("\"\(self.machine.remoteName ?? "this Mac", privacy: .public)\" is reached over \(isSameConnection ? "the connection from before" : "a new connection", privacy: .public)")
        onAction(.reached(machine, isSameConnection: isSameConnection))
    }

    func endCheck() {
        check?.waiting.cancel()
        check = nil
    }

    /// Gives the connection up, which its machine's tabs wait for already: as dead, to be
    /// made anew, or in doubt, to be proven.
    private func giveUp(asDead isDead: Bool) {
        gaveUp = true
        isInDoubt = true
        check = nil

        if isDead {
            agent.giveUpAsDead()
        } else {
            agent.giveUp()
        }
    }

    /// Waits for a line, which cancels it. Nothing for a while is a suspicion, and
    /// nothing for longer gives the connection up as dead.
    ///
    /// Not so when a request is on its way and the system told of no wake, which it does
    /// within a second or so: the app stood still for a moment then, and the agent, which
    /// answers one request at a time, may be busy with a session it starts. The
    /// connection is in doubt as ever, and is proven.
    private func waitForALine(within limits: WakeCheck) -> Task<Void, Never> {
        Task {
            var last = timing.now

            for (time, isLast) in [(limits.suspicion, false), (limits.answer - limits.suspicion, true)] {
                guard (try? await timing.sleep(for: time)) != nil, !Task.isCancelled else {
                    return
                }

                let now = timing.now
                let before = last

                last = now

                // Asleep again: whatever was to come had no chance to.
                guard now - before <= time + limits.oversleep else {
                    beginCheck(within: limits, isToldOfTheWake: false)

                    return
                }

                if isLast {
                    let agentMayBeBusy = check?.isToldOfTheWake == false && !sentAt.isEmpty

                    giveUp(asDead: !agentMayBeBusy)
                } else if check?.isSuspected == false {
                    check?.isSuspected = true
                    sayItIsSuspected()
                }
            }
        }
    }
}
