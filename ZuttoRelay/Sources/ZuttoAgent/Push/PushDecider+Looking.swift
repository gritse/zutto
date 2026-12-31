//
//  PushDecider+Looking.swift
//  Zutto Agent
//

import ZuttoRelay

// What stands, and what is to be done about it now.

nonisolated extension PushDecider {
    /// Something that stands and that a phone is to be told of.
    private struct Wanted {
        let need: PushNeed

        /// When it may be sent if nothing happens until then: it is due, nothing holds it, and
        /// the agent's first while is over.
        let from: Int

        /// Whether it is kept back at this moment, by an app or by that while: also what is
        /// being sent is withdrawn then.
        let isKept: Bool
    }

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
    mutating func look(at moment: PushMoment) -> [PushOrder] {
        let now = moment.steady
        let silent = Set(phones.filter { isSilent($0, at: moment.wall) }.map(\.phone))
        var orders: [PushOrder] = []
        var next: [Int] = []
        var holds: [Pair: [PushNeed: PushHold]] = [:]

        for id in sessions.keys.sorted() {
            guard let session = sessions[id] else {
                continue
            }

            let needs = Self.needs(of: id, in: session)

            for index in phones.indices {
                let pair = Pair(phone: phones[index].phone, session: id)
                let quiet = max(quietUntil, silent.contains(pair.phone) ? silentSince.map { $0 + Self.askedLimitStands } ?? .min : .min)

                // Nothing of a session that is not watched is sent anew, as it is not known whether
                // it stands. Who is there is followed all the same.
                let wanted = follow(needs, for: index, of: pair, quietUntil: quiet, into: &holds, next: &next, at: now)

                next += tell(wanted, of: pair, isWatched: session.isWatched, orders: &orders, at: now)
            }
        }

        self.holds = holds
        nextLook = next.min()

        return orders
    }

    /// What of these needs a phone is to be told of: those that it wants, was not told of, and
    /// that nobody saw or had dropped, each with who holds it and from when on it may be sent.
    private mutating func follow(
        _ needs: [(PushNeed, PushRecord.Standing)],
        for index: Int,
        of pair: Pair,
        quietUntil quiet: Int,
        into holds: inout [Pair: [PushNeed: PushHold]],
        next: inout [Int],
        at now: Int
    ) -> [Wanted] {
        let phone = phones[index]
        let rules = phone.rules
        var wanted: [Wanted] = []

        for (need, standing) in needs where phone.wants(need) {
            let due = standing.start + rules.wait(for: need.state)
            var holding: [String: Int] = [:]
            var isDropped = false
            var isSeen = false

            for (app, client) in clients.apps {
                guard let active = rules.app(of: client.kind, for: need.state) else {
                    continue
                }

                if client.saw(standing.report, of: need.session, by: rules.seen(at: client.kind, of: need.state), rules: active) {
                    isSeen = true
                }

                // Whoever was there as it happened is not told, however soon they left. Only what the
                // app had heard of: a word can have waited while this machine slept, and say that
                // somebody is there who has long left.
                if rules.act(of: client.kind, on: need.state) == .drop, client.wasThere(for: standing.report, rules: active) {
                    isDropped = true
                }

                guard let until = client.isActive(until: active, at: now) else {
                    continue
                }

                switch rules.act(of: client.kind, on: need.state) {
                // What is to be dropped is held until the app says that it heard of it.
                case .hold, .drop:
                    holding[app] = until

                case .holdVisible where client.word.visible.contains(need.session):
                    holding[app] = until

                case .holdVisible, .send:
                    break
                }
            }

            guard !isSeen, !isDropped else {
                phones[index].note(need)

                continue
            }

            var hold = self.holds[pair]?[need] ?? PushHold()

            // Who closed the lid does not come back in a moment.
            hold.take(holding, at: now) { clients.apps[$0]?.word.away == .sleep ? 0 : rules.settle }
            holds[pair, default: [:]][need] = hold

            // However long somebody is there, it is held no longer than the phone says.
            let limit = rules.longest(for: need.state).map { standing.start + $0 } ?? .max

            wanted.append(Wanted(
                need: need,
                from: max(due, min(hold.free(settle: rules.settle) ?? due, limit), quiet),
                isKept: (hold.isHeld && limit > now) || quiet > now
            ))
        }

        return wanted
    }

    /// Decides what of these is sent now, and what is withdrawn, one at a time for a session and
    /// with a pause between two.
    ///
    /// - Returns: When there will be something to do about them.
    private mutating func tell(
        _ wanted: [Wanted],
        of pair: Pair,
        isWatched: Bool,
        orders: inout [PushOrder],
        at now: Int
    ) -> [Int] {
        var wanted = isWatched ? wanted : wanted.filter { $0.need == underWay[pair] }

        if let current = underWay[pair] {
            let overtaking = wanted.filter { $0.need.state.comes(before: current.state) }

            if wanted.contains(where: { $0.need == current && !$0.isKept }), !overtaking.contains(where: { $0.from <= now }) {
                return overtaking.map(\.from)
            }

            underWay[pair] = nil
            orders.append(.withdraw(current, phone: pair.phone))
        }

        guard isWatched else {
            return []
        }

        let free = sentAt[pair].map { $0 + Self.pause } ?? now

        if free <= now, let first = wanted.filter({ $0.from <= now }).map(\.need).min(by: Self.comes) {
            underWay[pair] = first
            orders.append(.send(first, phone: pair.phone))
            wanted.removeAll { !$0.need.state.comes(before: first.state) }
        }

        return wanted.map { max($0.from, free) }
    }

    /// Which of two needs of a session is told first: the more urgent one, then the one that
    /// began first.
    private static func comes(_ one: PushNeed, before other: PushNeed) -> Bool {
        one.state == other.state ? (one.began, one.record) < (other.began, other.record) : one.state.comes(before: other.state)
    }
}
