//
//  CatalogHandler+Lines.swift
//  Hangar
//

import HangarRelay

// What the handler does with one connection: hands on what the agent sends, and
// gives the connection up when a request goes unanswered for too long.

/// What one connection came to, once its lines ended.
nonisolated struct FollowedConnection: Equatable, Sendable {
    /// Whether any line of the agent's came: a connection that ends after one is
    /// tried again at once, the tries counted anew.
    var delivered = false

    /// Why it ended, as its channel said it, or `nil` when the channel did not say.
    var ending: CatalogTrouble?

    /// Whether the agent said it hands the catalog over (`retiring`).
    var saidRetiring = false

    /// Whether it ended because the agent handed the catalog over.
    var isHandOver: Bool {
        saidRetiring || ending == .handingOver
    }
}

extension CatalogHandler {
    /// Takes the lines of a connection until it ends.
    func follow(_ lines: AsyncStream<AgentLine>) async -> FollowedConnection {
        let watch = Task {
            await giveUpWhenUnanswered()
        }

        defer {
            watch.cancel()
        }

        var followed = FollowedConnection()

        for await line in lines {
            take(line, into: &followed)
        }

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
    /// Ends the connection once a request was sent longer ago than an answer takes.
    private func giveUpWhenUnanswered() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: times.answer / 4)

            guard let oldest = sentAt.values.min(), oldest + times.answer < .now else {
                continue
            }

            agent.disconnect()

            return
        }
    }
}
