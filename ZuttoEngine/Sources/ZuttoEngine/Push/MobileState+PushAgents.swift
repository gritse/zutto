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
    /// | Is a second name, and one before it is connected and took this phone on this connection | `push_unsubscribe`: it may have been told under this one too, and would ring twice for good |
    /// | Is a second name, and one before it is connected and has not answered | Nothing yet |
    /// | Is a second name, and none before it is connected | `push_subscribe`, with the keys of its own: never those of the first, as whoever answers at this name would get them |
    /// | Took this phone, and has other names that are not connected | `push_unsubscribe` for each of these too, as its agent is theirs, and one may have taken it with an answer that was lost. That says the phone's id for the other name and no key |
    /// | Told this phone, which wants nothing more | `push_unsubscribe` |
    /// | Is removed | Nothing: the server tells its agent |
    ///
    /// So whichever name is connected tells, and is told anew each time. What an agent took on
    /// an earlier connection decides nothing: it may have forgotten this phone since, or been
    /// told so by a word that arrived late, and it does not know what the person wants by now.
    mutating func followAgents() -> [MobileEffect] {
        guard push.isRead, push.isOn || !push.agents.isEmpty else {
            return []
        }

        let sameAs = push.isOn ? sameAs : [:]
        var effects: [MobileEffect] = []

        doubtWhatIsNotAnswered()
        push.agents = push.agents.filter { machines.record($0.key) != nil }

        for record in machines.saved {
            var agent = push.agents[record.id] ?? PushAgent()

            if !takesChanges(record.id) {
                agent.loseConnection()
            } else if agent.awaited == nil, let word = nextWord(for: record.id, agent, sameAs: sameAs) {
                agent.say(word)

                // Whoever ended this name before has to end it again, if nobody hears that the
                // agent took it now.
                if word.isTelling {
                    for other in push.agents.keys {
                        push.agents[other]?.ended.remove(word.phone)

                        if push.agents[other]?.awaited == .tellNoMore(phone: word.phone) {
                            push.agents[other]?.isOvertaken = true
                        }
                    }
                }

                effects += request(for: word, to: record.id).map { [.catalog(.send(record.id.catalog, $0))] } ?? []
            }

            if agent.test?.isSent == false, case .tell(let phone, _, _, _) = agent.told {
                agent.test?.isSent = true
                effects.append(.catalog(.send(record.id.catalog, .pushTest(id: CatalogOwnID.pushTest, phone: phone.uuidString))))
            }

            // Turned off, an agent is done with once it was told, or cannot be.
            let isDone = !push.isOn && agent.awaited == nil && agent.told?.isTelling != true

            push.agents[record.id] = isDone || agent == PushAgent() ? nil : agent
        }

        return effects
    }

    /// A word to end a name goes with its connection, and no answer says whether the agent took it,
    /// maybe behind the one to tell under that name, which then tells nobody.
    private mutating func doubtWhatIsNotAnswered() {
        for (id, agent) in push.agents where machines.record(id) == nil || !takesChanges(id) {
            if case .tellNoMore(let phone) = agent.awaited {
                tellAgain(phone, besides: id)
            }
        }
    }

    /// Has the name of this phone's id told once more, where it was told to tell. Turned off it is
    /// to hear that, and nothing else.
    private mutating func tellAgain(_ phone: UUID, besides id: Machine.ID) {
        guard push.isOn else {
            return
        }

        for (other, its) in push.agents where other != id && its.told?.phone == phone && its.told?.isTelling == true {
            push.agents[other]?.told = nil
        }
    }

    /// What a machine's agent is to be told next; `nil` when it knows everything, or nothing is
    /// known yet.
    private func nextWord(for id: Machine.ID, _ agent: PushAgent, sameAs: [Machine.ID: Machine.ID]) -> PushAgent.Word? {
        if let word = word(for: id, told: agent.told, sameAs: sameAs), word != agent.told {
            return word
        }

        guard push.isOn, agent.takesWhatItWasTold else {
            return nil
        }

        let phones = names(of: id, sameAs: sameAs).filter { $0 != id && !takesChanges($0) }.compactMap { name in
            push.shared.machines.first { $0.machine == name.rawValue }?.phone
        }

        return phones.first { !agent.ended.contains($0) }.map { .tellNoMore(phone: $0) }
    }

    /// What a machine's agent is to be told about this machine itself.
    private func word(for id: Machine.ID, told: PushAgent.Word?, sameAs: [Machine.ID: Machine.ID]) -> PushAgent.Word? {
        guard push.isOn else {
            guard case .tell(let phone, _, _, _) = told else {
                return nil
            }

            return .tellNoMore(phone: phone)
        }

        guard push.areKeysKept, let machine = push.shared.machines.first(where: { $0.machine == id.rawValue }) else {
            return nil
        }

        let before = names(of: id, sameAs: sameAs).prefix { $0 != id }

        let connected = before.filter(takesChanges)

        guard connected.isEmpty else {
            // It is being told under that one, and until it took that, this one goes on.
            return connected.contains { push.agents[$0]?.takesWhatItWasTold == true } ? .tellNoMore(phone: machine.phone) : nil
        }

        return .tell(phone: machine.phone, address: machine.address, states: push.states, rules: push.usedRules)
    }

    private func request(for word: PushAgent.Word, to id: Machine.ID) -> CatalogRequest? {
        switch word {
        case .tell: subscription(of: id).map { .pushSubscribe(id: CatalogOwnID.pushSubscribe, $0) }
        case .tellNoMore(let phone): .pushUnsubscribe(id: CatalogOwnID.pushUnsubscribe, phone: phone.uuidString)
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

        guard reply.id != CatalogOwnID.pushTest else {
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

        guard let word = agent.awaited else {
            return []
        }

        agent.awaited = nil

        // Whatever it says: there is no such phone any more, or it never knew one, unless it was
        // told to tell it since.
        guard word.isTelling else {
            if !agent.isOvertaken {
                agent.ended.insert(word.phone)
            }

            agent.isOvertaken = false
            push.told[word.phone.uuidString] = nil

            if word == agent.told {
                agent.answered = nil
            }

            // That name may be connected by now, and was told to tell before this arrived: it
            // is told once more.
            tellAgain(word.phone, besides: id)

            return []
        }

        switch reply.status {
        case SessionExitStatus.done:
            agent.answered = (word, .takes(last: last?.result))

            // This name tells from now on, and no other does: they are ended next, or are told
            // to stop.
            for other in names(of: id, sameAs: sameAs) where other != id {
                if let phone = push.shared.machines.first(where: { $0.machine == other.rawValue })?.phone {
                    push.told[phone.uuidString] = nil
                }
            }

            effects.append(.noteTold(phone: word.phone, mark: word.mark, rules: word.rulesMark))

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
    static func words(of reply: CatalogReply) -> String {
        let line = RemoteStatus.reason(in: reply.message ?? "")

        return line.isEmpty ? MachineCatalog.words(refusingWith: reply.status) : line
    }
}
