//
//  PushDecider+Clock.swift
//  Zutto Agent
//

// A clock that was set back.

nonisolated extension PushDecider {
    /// Takes every moment that is later than now, as the clock was set back, for now. A
    /// phone's wish that began later begins now, and what stood by then and was not told,
    /// as it began before the wish, is noted as told: it began before the wish by the clock
    /// as it was.
    mutating func followClock(_ now: Int) {
        for (zutto, presence) in presences where presence.until - now > presence.length {
            presences[zutto]?.until = now + presence.length
        }

        for (pair, moment) in sentAt where moment > now {
            sentAt[pair] = now
        }

        for index in phones.indices {
            if let since = phones[index].missingSince, since > now {
                phones[index].missingSince = now
            }

            for (state, since) in phones[index].since where since > now {
                for (id, session) in sessions {
                    for (need, _) in Self.needs(of: id, in: session) where need.state.rawValue == state && need.began <= since {
                        phones[index].note(need)
                    }
                }

                phones[index].since[state] = now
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
}
