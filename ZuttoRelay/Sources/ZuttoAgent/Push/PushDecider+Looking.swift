//
//  PushDecider+Looking.swift
//  Zutto Agent
//

// What stands, and what is to be done about it now.

nonisolated extension PushDecider {
    /// Everything that stands of a session, with the record it is of.
    static func needs(of id: String, in session: Session) -> [(PushNeed, PushRecord.Standing)] {
        guard session.records[""] != nil else {
            return []
        }

        return session.records.flatMap { record, known in
            known.standing.compactMap { state, standing in
                guard record.isEmpty || state == .blocked else {
                    return nil
                }

                return (PushNeed(session: id, record: record, state: state, began: standing.began), standing)
            }
        }
    }

    /// Decides anew about every phone and session, and when to be asked again: at the first
    /// moment at which there is something to do, should nothing happen until then.
    ///
    /// What finished before the last input at a Mac is no news to who made it, and counts as
    /// told. What finished later is held as everything else while a Zutto says that somebody is
    /// there: starting something and getting up is just when a phone is to say that it finished.
    mutating func look(at now: Int) -> [PushOrder] {
        let leaves = presences.values.map(\.until).filter { $0 > now }.max()
        var orders: [PushOrder] = []
        var next: [Int] = []

        for id in sessions.keys.sorted() {
            guard let session = sessions[id] else {
                continue
            }

            let needs = session.isWatched ? Self.needs(of: id, in: session) : []

            for index in phones.indices {
                let phone = phones[index]
                let pair = Pair(phone: phone.phone, session: id)
                var wanted = needs.filter { phone.wants($0.0) }.map { need, standing in
                    (need: need, due: min(standing.began, standing.heard) + phone.delay * 1_000)
                }

                // One that has not asked for too long is told nothing until it did, or is forgotten.
                let holds = [leaves, isSilent(phone, at: now) ? silentSince.map { $0 + Self.askedLimitStands } : nil].compactMap(\.self).max()

                if let lastInput {
                    for (need, _) in wanted where need.state == .done && need.began < lastInput {
                        phones[index].note(need)
                    }

                    wanted.removeAll { $0.need.state == .done && $0.need.began < lastInput }
                }

                if let current = underWay[pair] {
                    // Of a session that is not watched it is not known whether it stands.
                    let stands = session.isWatched ? wanted.contains { $0.need == current } : phone.wants(current)
                    let overtaking = wanted.filter { $0.need.state.comes(before: current.state) }

                    if stands, holds == nil, !overtaking.contains(where: { $0.due <= now }) {
                        next += overtaking.map(\.due)

                        continue
                    }

                    underWay[pair] = nil
                    orders.append(.withdraw(current, phone: phone.phone))
                }

                let free = max(sentAt[pair].map { $0 + Self.pause } ?? now, holds ?? now)

                if free <= now, let first = wanted.filter({ $0.due <= now }).map(\.need).min(by: Self.comes) {
                    underWay[pair] = first
                    orders.append(.send(first, phone: phone.phone))
                    wanted.removeAll { !$0.need.state.comes(before: first.state) }
                }

                next += wanted.map { max($0.due, free) }
            }
        }

        nextLook = next.min()

        return orders
    }

    /// Which of two needs of a session is told first: the more urgent one, then the one that
    /// began first.
    private static func comes(_ one: PushNeed, before other: PushNeed) -> Bool {
        one.state == other.state ? (one.began, one.record) < (other.began, other.record) : one.state.comes(before: other.state)
    }
}
