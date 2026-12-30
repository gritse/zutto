//
//  PushDecider+Taking.swift
//  Zutto Agent
//

import ZuttoRelay

// What each thing that happened changes of what the decider knows.

nonisolated extension PushDecider {
    /// Takes a session's records in place of those before. What a phone was told of a record
    /// that is gone is forgotten: one that comes back begins anew.
    mutating func hear(_ records: [CatalogProgramStatus], of session: String, at now: Int) {
        let before = sessions[session]
        var heard = Session()

        for record in records {
            heard.records[record.id] = PushRecord(record, after: before?.records[record.id], isWatched: before != nil, at: now)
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
    mutating func end(_ session: String) -> [PushOrder] {
        sessions[session] = nil

        for index in phones.indices {
            phones[index].told[session] = nil
        }

        sentAt = sentAt.filter { $0.key.session != session }

        return withdraw { $0.session == session }
    }

    /// A phone is gone, on its own word.
    mutating func forget(_ phone: String) -> [PushOrder] {
        phones.removeAll { $0.phone == phone }
        sinceBefore[phone] = nil
        sentAt = sentAt.filter { $0.key.phone != phone }

        return withdraw { $0.phone == phone }
    }

    /// Whether a phone has not asked to be told for too long.
    func isSilent(_ phone: PushWish, at now: Int) -> Bool {
        phone.asked.map { now - $0 >= Self.askedLimit } ?? false
    }

    /// Forgets the phones that have not asked to be told for too long (`askedLimit`), once that
    /// has stood for an hour, in which it is told nothing (`look`): a machine that starts with a
    /// clock far ahead has it set right by then. The hour begins anew at a start and at a wake. One whose clock stays wrong forgets them, and each is known again when it next
    /// connects. A phone that was kept without the moment it asked begins to count now.
    mutating func forgetWhoStoppedAsking(at now: Int) -> [PushOrder] {
        for index in phones.indices where phones[index].asked == nil {
            phones[index].asked = now
        }

        let silent = phones.filter { isSilent($0, at: now) }.map(\.phone)

        guard !silent.isEmpty else {
            silentSince = nil

            return []
        }

        guard let since = silentSince, since <= now else {
            silentSince = now

            return []
        }

        guard now - since >= Self.askedLimitStands else {
            return []
        }

        silentSince = nil

        return silent.flatMap { forget($0) + [.forget(phone: $0)] }
    }

    /// Stops what is being sent of these.
    mutating func withdraw(where isMeant: (Pair) -> Bool) -> [PushOrder] {
        let stopped = underWay.filter { isMeant($0.key) }.sorted { ($0.key.phone, $0.key.session) < ($1.key.phone, $1.key.session) }

        for (pair, _) in stopped {
            underWay[pair] = nil
        }

        return stopped.map { .withdraw($0.value, phone: $0.key.phone) }
    }

    /// Notes until when somebody is at the Mac. Of too many Zuttos the one whose word ends
    /// first goes.
    mutating func note(presence seconds: Int, of zutto: String, at now: Int) {
        guard seconds > 0 else {
            presences[zutto] = nil

            return
        }

        let length = min(seconds, Self.longestPresence) * 1_000

        presences = presences.filter { $0.value.until > now }
        presences[zutto] = Presence(until: now + length, length: length)

        if presences.count > Self.mostZuttos, let first = presences.min(by: { ($0.value.until, $0.key) < ($1.value.until, $1.key) }) {
            presences[first.key] = nil
        }
    }

    /// Takes how a sending ended. One that was withdrawn meanwhile can still have arrived,
    /// and counts as told then; anything else that is said of it is about a way to the phone
    /// that may not be its own any more, and counts for nothing.
    mutating func take(_ outcome: PushOutcome, of need: PushNeed?, for phone: String, at now: Int) -> [PushOrder] {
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

        // Only what still stands: one that arrived late would take the place of what the phone was
        // told since, which would then be sent again.
        if let need, sessions[need.session]?.records[need.record]?.standing[need.state]?.began == need.began {
            phones[index].note(need)
        }

        switch outcome {
        case .sent:
            phones[index].missingSince = nil

            if let pair, sessions[pair.session] != nil {
                sentAt[pair] = now
            }

        case .unknownAddress:
            let since = phones[index].missingSince ?? now

            phones[index].missingSince = since

            guard now - since < Self.missingLimit else {
                return forget(phone) + [.forget(phone: phone)]
            }

        case .removed:
            return forget(phone) + [.forget(phone: phone)]

        case .refused, .unreachable, .noCertificates:
            break
        }

        return []
    }
}
