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

        /// When it began, and whether it may be sent though somebody is there, as it was held for as
        /// long as the phone wants.
        let start: Int
        let isByLongest: Bool

        /// When it may be sent if nothing happens until then: it is due, nothing holds it, and
        /// the agent's first while is over.
        let from: Int

        /// Whether it is kept back at this moment, by an app or by that while: also what is
        /// being sent is withdrawn then.
        let isKept: Bool
    }

    /// Everything that stands of a session, with the record it is of, the first that is told first.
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
        .sorted { comes($0.0, before: $1.0) }
    }

    /// Decides anew about every phone and session, and when to be asked again: at the first
    /// moment at which there is something to do, should nothing happen until then.
    mutating func look(at moment: PushMoment) -> [PushOrder] {
        let now = moment.steady
        let silent = Set(phones.filter { isSilent($0, at: moment.wall) }.map(\.phone))
        var orders: [PushOrder] = []
        var next: [Int] = []
        var holds: [Pair: [PushNeed: PushHold]] = [:]
        var standing: Set<PushNeed> = []

        noteWhoIsThere(at: now)

        for id in sessions.keys.sorted() {
            guard let session = sessions[id] else {
                continue
            }

            let needs = Self.needs(of: id, in: session)

            standing.formUnion(needs.map(\.0))

            for index in phones.indices {
                let pair = Pair(phone: phones[index].phone, session: id)
                let quiet = max(quietUntil, silent.contains(pair.phone) ? silentSince.map { $0 + Self.askedLimitStands } ?? .min : .min)

                // Nothing of a session that is not watched is sent anew, as it is not known whether
                // it stands. Who is there is followed all the same.
                let wanted = follow(needs, for: index, of: pair, quietUntil: quiet, into: &holds, next: &next, at: now)

                next += tell(wanted, of: pair, isWatched: session.isWatched, orders: &orders, at: now)
            }
        }

        endStories(without: standing, at: now)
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

        // In one order, so that the log names the same app each time.
        let apps = clients.apps.sorted { $0.key < $1.key }

        for (need, standing) in needs {
            guard phone.wants(need) else {
                noteNotAsked(need, from: standing.start, by: phone, at: now)

                continue
            }

            let due = standing.start + rules.wait(for: need.state)
            var holding: [String: Int] = [:]
            var isDropped = false
            var isDone: PushNews.What?
            var isSeen = false

            for (app, client) in apps {
                guard let active = rules.app(of: client.kind, for: need.state) else {
                    continue
                }

                if client.saw(standing.report, of: need.session, by: rules.seen(at: client.kind, of: need.state), rules: active) {
                    isSeen = true
                    isDone = isDone ?? .seen(need, phone: pair.phone, at: who(app, client, at: now), by: rules.seen(at: client.kind, of: need.state))
                }

                // Whoever was there as it happened is not told, however soon they left. Only what the
                // app had heard of: a word can have waited while this machine slept, and say that
                // somebody is there who has long left.
                if rules.act(of: client.kind, on: need.state) == .drop, client.wasThere(for: standing.report, rules: active) {
                    isDropped = true
                    isDone = isDone ?? .dropped(need, phone: pair.phone, at: who(app, client, at: now))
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

                if let isDone {
                    close(need, for: pair.phone, with: isDone, at: now)
                }

                continue
            }

            var hold = self.holds[pair]?[need] ?? PushHold()

            // Who closed the lid does not come back in a moment.
            hold.take(holding, at: now) { clients.apps[$0]?.word.away == .sleep ? 0 : rules.settle }
            holds[pair, default: [:]][need] = hold

            // However long somebody is there, it is held no longer than the phone says.
            let limit = rules.longest(for: need.state).map { standing.start + $0 } ?? .max

            tellStory(
                of: need,
                for: pair.phone,
                holding: Array(holding.keys),
                isByLongest: limit <= now,
                hold: hold,
                isQuiet: quiet > now,
                isDue: due <= now,
                rules: rules,
                at: now
            )

            wanted.append(Wanted(
                need: need,
                start: standing.start,
                isByLongest: hold.isHeld && limit <= now,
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
            noteWithdrawn(current, from: pair.phone, whyWithdrawn(current, of: pair, wanted), at: now)
        }

        guard isWatched else {
            return []
        }

        let free = sentAt[pair].map { $0 + Self.pause } ?? now

        if free <= now, let first = wanted.filter({ $0.from <= now }).min(by: { Self.comes($0.need, before: $1.need) }) {
            underWay[pair] = first.need
            orders.append(.send(first.need, phone: pair.phone))
            noteSending(first.need, to: pair.phone, began: first.start, isLongest: first.isByLongest, at: now)
            wanted.removeAll { !$0.need.state.comes(before: first.need.state) }
        }

        return wanted.map { max($0.from, free) }
    }

    /// Why what is being sent is taken back, for the log.
    private func whyWithdrawn(_ need: PushNeed, of pair: Pair, _ wanted: [Wanted]) -> PushNews.Withdrawn {
        guard let found = wanted.first(where: { $0.need == need }) else {
            return stories[need]?.phases[pair.phone] == .done ? .seen : .over
        }

        return found.isKept ? .isBack : .moreUrgent
    }

    /// Which of two needs of a session is told first: the more urgent one, then the one that
    /// began first.
    private static func comes(_ one: PushNeed, before other: PushNeed) -> Bool {
        one.state == other.state ? (one.began, one.record) < (other.began, other.record) : one.state.comes(before: other.state)
    }
}
