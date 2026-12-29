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

        /// Whether nothing came for so long that the machine's tabs were told to wait.
        var isSuspected: Bool

        /// The wait for a line.
        var waiting: Task<Void, Never>
    }

    /// How a wait went: as long as asked, or far longer, as this Mac slept meanwhile.
    enum Waited {
        case asAsked
        case overslept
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
            beginCheck(within: limits)
        } else if let tryingSince, tryingSince + limits.oversleep < timing.now {
            tryAnew()
        }
    }

    /// Waits, and says how that went, or `nil` when the task was cancelled.
    func wait(_ time: Duration) async -> Waited? {
        let asked = timing.now

        guard (try? await timing.sleep(for: time)) != nil, !Task.isCancelled else {
            return nil
        }

        guard let limits = times.wakeCheck, timing.now - asked > time + limits.oversleep else {
            return .asAsked
        }

        return .overslept
    }

    /// Looks whether the connection is there, from now on: a `ping` goes out, also while
    /// a request is on its way, and nothing that was sent before counts as late for the
    /// sleep.
    func beginCheck(within limits: WakeCheck) {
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
        check = Check(ping: ping, isSuspected: check?.isSuspected ?? false, waiting: waitForALine(within: limits))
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
    /// look. Any other line takes a suspicion back, and has the answer waited for anew.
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
        } else {
            self.check = Check(ping: check.ping, isSuspected: false, waiting: waitForALine(within: limits))
        }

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

    /// Waits for a line, which cancels it. Nothing for a while is a suspicion, and
    /// nothing for longer gives the connection up as dead.
    private func waitForALine(within limits: WakeCheck) -> Task<Void, Never> {
        Task {
            for (time, isLast) in [(limits.suspicion, false), (limits.answer - limits.suspicion, true)] {
                guard let waited = await wait(time) else {
                    return
                }

                // Asleep again: whatever was to come had no chance to.
                guard waited == .asAsked else {
                    beginCheck(within: limits)

                    return
                }

                if isLast {
                    gaveUp = true
                    check = nil
                    agent.giveUpAsDead()
                } else if check?.isSuspected == false {
                    check?.isSuspected = true
                    sayItIsSuspected()
                }
            }
        }
    }
}
