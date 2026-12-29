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

    /// Decides anew about every phone and session, and when to be asked again.
    mutating func look(at now: Int) -> [PushOrder] {
        let leaves = presences.values.map(\.until).filter { $0 > now }.max()
        var orders: [PushOrder] = []
        var next: [Int] = []

        for id in sessions.keys.sorted() {
            guard let session = sessions[id], session.isWatched else {
                continue
            }

            let needs = Self.needs(of: id, in: session)

            for phone in phones {
                let pair = Pair(phone: phone.phone, session: id)
                let wanted = needs.filter { phone.wants($0.0) }.map { need, standing in
                    (need: need, due: min(standing.began, standing.heard) + phone.delay * 1_000)
                }
                let due = wanted.filter { $0.due <= now }.map(\.need).min(by: Self.comes)

                next += wanted.map(\.due).filter { $0 > now }

                if let current = underWay[pair] {
                    let isOvertaken = due.map { $0.state.comes(before: current.state) } ?? false

                    guard isOvertaken || !wanted.contains(where: { $0.need == current }) else {
                        continue
                    }

                    underWay[pair] = nil
                    orders.append(.withdraw(current, phone: phone.phone))
                }

                guard let due else {
                    continue
                }

                let free = max(sentAt[pair].map { $0 + Self.pause } ?? now, leaves ?? now)

                guard free <= now else {
                    next.append(free)

                    continue
                }

                underWay[pair] = due
                orders.append(.send(due, phone: phone.phone))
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
