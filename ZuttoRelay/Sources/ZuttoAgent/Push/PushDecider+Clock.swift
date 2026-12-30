//
//  PushDecider+Clock.swift
//  Zutto Agent
//

// A clock that was set back.

nonisolated extension PushDecider {
    /// Takes every moment that is later than now, as the clock was set back, for now. A wish
    /// of a phone's that began later than now has no beginning any more: whatever begins from
    /// here on is wanted, and could seem to begin before any moment that is set for it now.
    /// What stands already and began before the wish, by the clock as it was, is noted as told
    /// instead, and so is it of a session that was not heard yet once it is.
    ///
    /// When a phone last asked stays as it is: a machine that starts with a clock of long ago
    /// would have every phone silent for years once that is set right.
    mutating func followClock(_ now: Int) {
        for (zutto, presence) in presences where presence.until - now > presence.length {
            presences[zutto]?.until = now + presence.length
        }

        lastInput = lastInput.map { min($0, now) }

        for (pair, moment) in sentAt where moment > now {
            sentAt[pair] = now
        }

        for index in phones.indices {
            if let since = phones[index].missingSince, since > now {
                phones[index].missingSince = now
            }

            for (state, since) in phones[index].since where since > now {
                for (id, session) in sessions {
                    note(whatStoodIn: id, session, of: state, before: since, for: index)
                }

                sinceBefore[phones[index].phone, default: [:]][state] = since
                phones[index].since[state] = 0
            }
        }

        for (id, session) in sessions {
            for (record, known) in session.records {
                for (state, standing) in known.standing where standing.heard > now {
                    sessions[id]?.records[record]?.standing[state]?.heard = now
                }
            }
        }
    }

    /// Notes of a session that is heard the first time what a clock that was set back since
    /// would have told, as it began before the phone wanted it.
    mutating func noteWhatStoodBefore(in id: String, _ session: Session) {
        for index in phones.indices {
            for (state, since) in sinceBefore[phones[index].phone] ?? [:] {
                note(whatStoodIn: id, session, of: state, before: since, for: index)
            }
        }
    }

    private mutating func note(whatStoodIn id: String, _ session: Session, of state: String, before since: Int, for index: Int) {
        for (need, _) in Self.needs(of: id, in: session) where need.state.rawValue == state && need.began <= since {
            phones[index].note(need)
        }
    }
}
