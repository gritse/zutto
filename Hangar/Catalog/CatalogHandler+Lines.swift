//
//  CatalogHandler+Lines.swift
//  Hangar
//

import HangarRelay

// What the handler does with one connection: hands on what the agent sends, and
// gives the connection up when a request goes unanswered for too long.

extension CatalogHandler {
    /// Takes the lines of a connection until it ends.
    ///
    /// - Returns: Whether any line came: a connection that ends after one is tried
    ///   again at once, the tries counted anew.
    func follow(_ lines: AsyncStream<AgentLine>) async -> Bool {
        let watch = Task {
            await giveUpWhenUnanswered()
        }

        defer {
            watch.cancel()
        }

        var delivered = false

        for await line in lines {
            delivered = true
            take(line)
        }

        return delivered
    }

    private func take(_ line: AgentLine) {
        switch line {
        case .event(let event):
            // The connection ends after it: the next agent is asked then.
            guard event.event != CatalogEvent.retiringWord else {
                return
            }

            onAction(.told(.thisMac, event))

        case .reply(let reply):
            // Asked again of the next agent, with its id: the window keeps it.
            guard reply.status != CatalogReply.handingOverStatus else {
                return
            }

            if let id = reply.id {
                sentAt[id] = nil
            }

            onAction(.replied(.thisMac, reply))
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
