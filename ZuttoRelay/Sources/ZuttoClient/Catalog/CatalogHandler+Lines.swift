//
//  CatalogHandler+Lines.swift
//  Zutto
//

import ZuttoProtocol

// What the handler does with one connection: hands on what the agent sends, sends a
// `ping` when the connection is quiet for a while (`Times.heartbeat`), says when it
// stayed long enough to count as a good one, and gives the connection up when a
// request or a `ping` goes unanswered for too long.

/// What one connection came to, once its lines ended.
nonisolated struct FollowedConnection: Equatable, Sendable {
    /// Whether any line of the agent's came: a connection that ends after one is
    /// tried again at once, the tries counted anew.
    var delivered = false

    /// Why it ended, as its channel said it, or `nil` when the channel did not say.
    var ending: CatalogTrouble?

    /// Whether the agent said it hands the catalog over (`retiring`).
    var saidRetiring = false

    /// Whether the handler gave it up for a request or a `ping` left unanswered.
    var gaveUp = false

    /// Whether it ended because the agent handed the catalog over.
    var isHandOver: Bool {
        saidRetiring || ending == .handingOver
    }
}

extension CatalogHandler {
    /// Takes the lines of a connection until it ends.
    func follow(_ lines: AsyncStream<AgentLine>) async -> FollowedConnection {
        heard = timing.now
        pingSentAt = nil
        gaveUp = false
        isInDoubt = false
        isFollowing = true

        let watch = Task {
            await giveUpWhenUnanswered()
        }

        let health = Task { [timing, times, machine] in
            guard (try? await timing.sleep(for: times.healthy)) != nil, !Task.isCancelled else {
                return
            }

            onAction(.stayedConnected(machine))
        }

        endWatching()
        watching = [watch, health]

        // One that was stopped leaves alone what a later one has.
        defer {
            watch.cancel()
            health.cancel()

            if !Task.isCancelled {
                isFollowing = false
                endWatching()
            }
        }

        var followed = FollowedConnection()

        for await line in lines {
            // Stopped: what the stream still holds is handed on to nobody. Whoever is
            // told may follow another machine under this one's name by now, and
            // would take these lines for that machine's.
            guard !Task.isCancelled else {
                break
            }

            heard = timing.now
            tellTheCheck(of: line)
            take(line, into: &followed)
        }

        followed.gaveUp = gaveUp

        return followed
    }

    private func take(_ line: AgentLine, into followed: inout FollowedConnection) {
        switch line {
        case .event(let event):
            followed.delivered = true

            // The connection ends after it: the next agent is asked then.
            guard event.event != CatalogEvent.retiringWord else {
                followed.saidRetiring = true

                return
            }

            onAction(.told(machine, event))

        case .reply(let reply):
            followed.delivered = true

            // The heartbeat's, which is nobody else's business.
            guard reply.id != Self.pingID else {
                pingSentAt = nil

                return
            }

            // A look's after a sleep, which heard it already (`tellTheCheck`).
            guard !isOfACheck(reply) else {
                return
            }

            // Asked again of the next agent, with its id: the window keeps it.
            guard reply.status != CatalogReply.handingOverStatus else {
                return
            }

            if let id = reply.id {
                sentAt[id] = nil
            }

            onAction(.replied(machine, reply))

        // Why it ended is no line of the agent's.
        case .ended(let trouble):
            followed.ending = trouble
        }
    }

    /// Whether what was sent then has waited too long for its answer: nothing has arrived for as
    /// long as the answer may take, or it waited for `times.longestAnswer` whatever arrived.
    private func isLate(_ sent: ContinuousClock.Instant, _ limit: Duration, at now: ContinuousClock.Instant) -> Bool {
        let quietSince = max(sent, agent.heard ?? sent)

        return quietSince + limit < now || sent + max(times.longestAnswer, limit) < now
    }

    /// Ends the connection once a request was sent longer ago than an answer takes,
    /// or a `ping` longer ago than its answer takes, and sends a `ping` when the agent
    /// said nothing for `times.heartbeat` and nothing asked is on its way: a request
    /// has a limit of its own, and a `ping` behind it would wait for it.
    ///
    /// A wait that took far longer than asked says that this Mac slept, or the app stood
    /// still: what was on its way meanwhile is not late, and the connection is looked
    /// at instead (`beginCheck`). It is noticed here, as the system tells of a wake
    /// only a moment after what waited goes on. While such a look is under way, it
    /// alone says whether the connection is there.
    ///
    /// Each turn reads the time once, and tells by that one reading both how long it is
    /// since the turn before and whether anything is late. So a sleep is seen wherever
    /// in a turn it falls: with a reading for each, one that fell between the two made
    /// everything late with no sleep to be seen.
    private func giveUpWhenUnanswered() async {
        let step = min(times.answer, times.pingAnswer, times.heartbeat ?? times.answer) / 4

        var last = timing.now

        while !Task.isCancelled {
            guard (try? await timing.sleep(for: step)) != nil, !Task.isCancelled else {
                return
            }

            let now = timing.now
            let before = last

            last = now

            if let limits = times.wakeCheck, now - before > step + limits.oversleep {
                // The notice of the wake may have come first, and has it looked at.
                if checkedAt.map({ $0 <= before }) ?? true {
                    beginCheck(within: limits, isToldOfTheWake: false)
                }

                continue
            }

            guard check == nil else {
                continue
            }

            let isRequestLate = sentAt.values.min().map { isLate($0, times.answer, at: now) } ?? false
            let isPingLate = pingSentAt.map { isLate($0, times.pingAnswer, at: now) } ?? false

            if isRequestLate || isPingLate {
                gaveUp = true

                // Its tabs may ride a connection that is gone: they wait until the next
                // try, which is made at once, says so or not.
                if times.wakeCheck != nil {
                    isInDoubt = true
                    sayItIsSuspected()
                }

                agent.giveUp()

                return
            }

            if let heartbeat = times.heartbeat, pingSentAt == nil, sentAt.isEmpty, heard + heartbeat <= now {
                pingSentAt = now
                agent.send(.ping(id: Self.pingID))
            }
        }
    }
}
