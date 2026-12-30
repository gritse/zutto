//
//  MobileState+PushAgents.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoPush

// What each machine's agent is told about this phone, over the connection there is anyway. It
// has no part in anything else on it: a reply to it is taken here, before the shared library's
// part sees it, and changes nothing there.

nonisolated extension MobileState {
    /// Has every connected machine's agent know what it is to know: at each connection anew,
    /// and when it is something else by now. One word at a time for each, so that an answer
    /// says what it is to.
    ///
    /// | The machine | What its agent is told |
    /// |---|---|
    /// | Is to tell this phone | `push_subscribe` |
    /// | Is one listed before it, under a second name | `push_unsubscribe`: it may have been told before anybody knew, and would ring twice for good |
    /// | Told this phone, which wants nothing more | `push_unsubscribe` |
    /// | Is removed | Nothing: the server tells its agent |
    mutating func followAgents() -> [MobileEffect] {
        guard push.isRead, push.isOn || !push.agents.isEmpty else {
            return []
        }

        let sameAs = push.isOn ? sameAs : [:]
        var effects: [MobileEffect] = []

        push.agents = push.agents.filter { machines.record($0.key) != nil }

        for record in machines.saved {
            var agent = push.agents[record.id] ?? PushAgent()

            if !takesChanges(record.id) {
                agent.loseConnection()
            } else if !agent.isAwaited, let word = word(for: record.id, told: agent.told, sameAs: sameAs), word != agent.told {
                agent.told = word
                agent.isAwaited = true
                effects += request(for: word, to: record.id).map { [.catalog(.send(record.id.catalog, $0))] } ?? []
            }

            if agent.test?.isSent == false, case .tell(let phone, _, _) = agent.told {
                agent.test?.isSent = true
                effects.append(.catalog(.send(record.id.catalog, .pushTest(id: PushRequestID.test, phone: phone.uuidString))))
            }

            // Turned off, an agent is done with once it was told, or cannot be.
            let isDone = !push.isOn && !agent.isAwaited && agent.told?.isTelling != true

            push.agents[record.id] = isDone || agent == PushAgent() ? nil : agent
        }

        return effects
    }

    /// What a machine's agent is to be told now; `nil` when there is nothing to say to it, or
    /// nothing is known yet.
    private func word(for id: Machine.ID, told: PushAgent.Word?, sameAs: [Machine.ID: Machine.ID]) -> PushAgent.Word? {
        guard push.isOn else {
            guard case .tell(let phone, _, _) = told else {
                return nil
            }

            return .tellNoMore(phone: phone)
        }

        guard push.areKeysKept, let machine = push.shared.machines.first(where: { $0.machine == id.rawValue }) else {
            return nil
        }

        guard sameAs[id] == nil else {
            return .tellNoMore(phone: machine.phone)
        }

        return .tell(phone: machine.phone, address: machine.address, states: push.states)
    }

    private func request(for word: PushAgent.Word, to id: Machine.ID) -> CatalogRequest? {
        switch word {
        case .tell: subscription(of: id).map { .pushSubscribe(id: PushRequestID.subscribe, $0) }
        case .tellNoMore(let phone): .pushUnsubscribe(id: PushRequestID.unsubscribe, phone: phone.uuidString)
        }
    }

    /// Takes the answer of a machine's agent to one of these requests.
    mutating func takePushReply(_ reply: CatalogReply, of machine: CatalogMachine) -> [MobileEffect] {
        guard let id = Machine.ID(machine), var agent = push.agents[id] else {
            return []
        }

        defer {
            push.agents[id] = agent
        }

        let last = reply.push?.last
        var effects: [PushEffect] = []

        if last?.result == Self.unknownAddress, let at = last?.at {
            effects.append(.noteUnknownAddress(id, at: at))
        }

        guard reply.id != PushRequestID.test else {
            // The message may be here already.
            guard agent.test?.stage == .asked, let number = agent.test?.number else {
                return effects.map(MobileEffect.push)
            }

            if reply.status == SessionExitStatus.done, last?.result == Self.sent {
                agent.test?.stage = .sent
                effects.append(.waitForTest(id, number: number, PushState.testLimit))
            } else {
                agent.test?.stage = .failed(result: last?.result, said: reply.status == SessionExitStatus.done ? nil : Self.words(of: reply))
            }

            return effects.map(MobileEffect.push)
        }

        guard agent.isAwaited, let word = agent.told else {
            return []
        }

        agent.isAwaited = false

        guard word.isTelling else {
            agent.answered = nil
            push.told[word.phone.uuidString] = nil

            return []
        }

        switch reply.status {
        case SessionExitStatus.done:
            agent.answered = (word, .takes(last: last?.result))
            push.told[word.phone.uuidString] = word.mark

        case SessionExitStatus.usage:
            agent.answered = (word, .isTooOld)
            push.told[word.phone.uuidString] = nil

        default:
            agent.answered = (word, .refuses(said: Self.words(of: reply)))
            push.told[word.phone.uuidString] = nil
        }

        return effects.map(MobileEffect.push)
    }

    /// The agent's own words for how the last message went, of those that mean something here.
    static let sent = "sent"
    static let unknownAddress = "unknown_address"
    static let unreachable = "unreachable"
    static let noCertificates = "no_certificates"

    /// An agent's words for a person: one line of them, or its status where none is left.
    private static func words(of reply: CatalogReply) -> String {
        let line = RemoteStatus.reason(in: reply.message ?? "")

        return line.isEmpty ? MachineCatalog.words(refusingWith: reply.status) : line
    }
}
