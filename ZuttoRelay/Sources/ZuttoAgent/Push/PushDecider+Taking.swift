//
//  PushDecider+Taking.swift
//  Zutto Agent
//

import ZuttoRelay

// What each thing that happened changes of what the decider knows.

nonisolated extension PushDecider {
    /// Takes a session's records in place of those before. What a phone was told of a record
    /// that is gone is forgotten: one that comes back begins anew.
    mutating func hear(_ records: [CatalogProgramStatus], of session: String, at moment: PushMoment) {
        let before = sessions[session]
        var heard = Session()

        for record in records {
            heard.records[record.id] = PushRecord(record, after: before?.records[record.id], isWatched: before != nil, report: reports, at: moment)
        }

        sessions[session] = heard

        if before == nil {
            noteWhatStoodBefore(in: session, heard)
        }

        for index in phones.indices {
            if let told = phones[index].told[session] {
                let kept = told.filter { heard.records[$0.key] != nil }

                phones[index].told[session] = kept.isEmpty ? nil : kept
            }
        }
    }

    /// A session is gone, and with it everything about it.
    mutating func end(_ session: String, at now: Int) -> [PushOrder] {
        sessions[session] = nil

        for index in phones.indices {
            phones[index].told[session] = nil
        }

        sentAt = sentAt.filter { $0.key.session != session }

        return withdraw(.over, at: now) { $0.session == session }
    }

    /// A phone is gone, on its own word.
    mutating func forget(_ phone: String, at now: Int) -> [PushOrder] {
        note(.forgotten(phone: phone), at: now)

        phones.removeAll { $0.phone == phone }
        sinceBefore[phone] = nil
        sentAt = sentAt.filter { $0.key.phone != phone }

        knownSince[phone] = nil
        tooLong.remove(phone)

        for need in stories.keys {
            stories[need]?.leaveOut(phone)
        }

        return withdraw(nil, at: now) { $0.phone == phone }
    }

    /// Whether a phone has not asked to be told for too long.
    func isSilent(_ phone: PushWish, at now: Int) -> Bool {
        phone.asked.map { now - $0 >= Self.askedLimit } ?? false
    }

    /// Forgets the phones that have not asked to be told for too long (`askedLimit`), once that
    /// has stood for an hour, in which it is told nothing (`look`): a machine that starts with a
    /// clock far ahead has it set right by then. The hour begins anew at a start and at a wake. One
    /// whose clock stays wrong forgets them, and each is known again when it next connects. A phone that was kept without the moment it asked begins to count now.
    mutating func forgetWhoStoppedAsking(at moment: PushMoment) -> [PushOrder] {
        let now = moment.steady

        for index in phones.indices where phones[index].asked == nil {
            phones[index].asked = moment.wall
        }

        let silent = phones.filter { isSilent($0, at: moment.wall) }.map(\.phone)

        guard !silent.isEmpty else {
            silentSince = nil

            return []
        }

        guard let since = silentSince else {
            silentSince = now

            return []
        }

        guard now - since >= Self.askedLimitStands else {
            return []
        }

        silentSince = nil

        return silent.flatMap { forget($0, at: now) + [.forget(phone: $0)] }
    }

    /// Stops what is being sent of these.
    ///
    /// - Parameter why: What the log says of it, or `nil` where that says it already.
    mutating func withdraw(_ why: PushNews.Withdrawn?, at now: Int, where isMeant: (Pair) -> Bool) -> [PushOrder] {
        let stopped = underWay.filter { isMeant($0.key) }.sorted { ($0.key.phone, $0.key.session) < ($1.key.phone, $1.key.session) }

        for (pair, need) in stopped {
            underWay[pair] = nil

            if let why {
                noteWithdrawn(need, from: pair.phone, why, at: now)
            }
        }

        return stopped.map { .withdraw($0.value, phone: $0.key.phone) }
    }

    /// Takes that time went by for whatever is held, by the rules as they were until now.
    mutating func passHolds(to now: Int) {
        for (pair, needs) in holds {
            guard let settle = phones.first(where: { $0.phone == pair.phone })?.rules.settle else {
                continue
            }

            holds[pair] = needs.mapValues { hold in
                var hold = hold

                hold.pass(to: now, settle: settle)

                return hold
            }
        }
    }

    /// Takes how a sending ended. One that was withdrawn meanwhile can still have arrived,
    /// and counts as told then; anything else that is said of it is about a way to the phone
    /// that may not be its own any more, and counts for nothing.
    mutating func take(_ outcome: PushOutcome, of need: PushNeed?, for phone: String, at moment: PushMoment) -> [PushOrder] {
        let pair = need.map { Pair(phone: phone, session: $0.session) }

        if let need, let pair {
            guard underWay[pair] == need || outcome == .sent else {
                return []
            }

            if underWay[pair] == need {
                underWay[pair] = nil
            }
        }

        guard let index = phones.firstIndex(where: { $0.phone == phone }) else {
            return []
        }

        if let need {
            _ = stories[need]?.go(to: .done, for: phone)
        }

        note(.ended(need, phone: phone, outcome), at: moment.steady)

        // Only what still stands: one that arrived late would take the place of what the phone was
        // told since, which would then be sent again.
        if let need, sessions[need.session]?.records[need.record]?.standing[need.state]?.began == need.began {
            phones[index].note(need)
        }

        switch outcome {
        case .sent:
            phones[index].missingSince = nil

            if let pair, sessions[pair.session] != nil {
                sentAt[pair] = moment.steady
            }

        case .unknownAddress:
            let since = phones[index].missingSince ?? moment.wall

            phones[index].missingSince = since

            guard moment.wall - since < Self.missingLimit else {
                return forget(phone, at: moment.steady) + [.forget(phone: phone)]
            }

        case .removed:
            return forget(phone, at: moment.steady) + [.forget(phone: phone)]

        case .refused, .unreachable, .noCertificates:
            break
        }

        return []
    }
}
