//
//  PushDecider+News.swift
//  Zutto Agent
//

import ZuttoRelay

// Why each thing is decided, for the log: noted as it is decided, and nothing here decides
// anything.

nonisolated extension PushDecider {
    /// Hands out what there is to say, once.
    mutating func takeNews() -> [PushNews] {
        defer {
            news = []
        }

        return news
    }

    mutating func note(_ what: PushNews.What, at moment: Int) {
        news.append(PushNews(at: moment, what: what))
    }

    // MARK: Of a need

    /// Follows a need for a phone that wants it and was not told: that it began, and what keeps it.
    ///
    /// - Parameters:
    ///   - holding: The apps that hold it, by their ids.
    ///   - hold: The same with when the last app that held it stopped, if one did.
    ///   - isQuiet: Whether it is kept as the agent started or woke a moment ago.
    ///   - isDue: Whether it lasted for as long as the phone says.
    mutating func tellStory(
        of need: PushNeed,
        for phone: String,
        holding: [String],
        isByLongest: Bool,
        hold: PushHold,
        isQuiet: Bool,
        isDue: Bool,
        rules: PushRules,
        at now: Int
    ) {
        begin(need, for: phone, at: now)

        if !holding.isEmpty, !isByLongest {
            if stories[need]?.hold(from: phone, by: Set(holding)) == true {
                note(.held(need, phone: phone, by: holding.sorted().compactMap { who($0, session: need.session, state: need.state, rules: rules, at: now) }), at: now)
            }
        } else if stories[need]?.phases[phone] == .held, !isByLongest {
            let stopped = hold.stopped ?? now

            _ = stories[need]?.go(to: .freed, for: phone)
            note(.freed(need, phone: phone, settle: (hold.freed ?? stopped) - stopped), at: stopped)
        } else if isQuiet, isDue, stories[need]?.phases[phone] == .new {
            _ = stories[need]?.go(to: .waits, for: phone)
            note(.waits(need, phone: phone), at: now)
        }
    }

    /// Says of something that began that a phone does not ask to be told of it, which is why it stays
    /// quiet: not of what stood already as the phone came, or this agent.
    ///
    /// - Parameter start: When it began, by the steady clock.
    mutating func noteNotAsked(_ need: PushNeed, from start: Int, by phone: PushWish, at now: Int) {
        guard !phone.states.contains(need.state.rawValue), start > knownSince[phone.phone] ?? started else {
            return
        }

        if stories[need, default: PushStory()].go(to: .done, for: phone.phone) {
            note(.notAsked(need, phone: phone.phone), at: now)
        }
    }

    /// Says what a phone asks for, when it is something else than before, as it was kept.
    mutating func noteAsked(_ phone: String, before: PushWish?, areTooLong: Bool, at now: Int) {
        guard let wish = phones.first(where: { $0.phone == phone }),
              wish.states != before?.states || wish.sent != before?.sent || areTooLong != tooLong.contains(phone)
        else {
            return
        }

        if before == nil {
            knownSince[phone] = now
        }

        if areTooLong {
            tooLong.insert(phone)
        } else {
            tooLong.remove(phone)
        }

        note(.asked(phone: phone, states: wish.states, rules: wish.sent, areTooLong: areTooLong), at: now)
    }

    private mutating func begin(_ need: PushNeed, for phone: String, at now: Int) {
        if stories[need] == nil {
            stories[need] = PushStory()
            note(.began(need), at: now)
        }

        if stories[need]?.phases[phone] == nil {
            _ = stories[need]?.go(to: .new, for: phone)
        }
    }

    /// It was seen, or is dropped: what is being sent of it is taken back.
    mutating func close(_ need: PushNeed, for phone: String, with what: PushNews.What, at now: Int) {
        begin(need, for: phone, at: now)

        if stories[need]?.go(to: .done, for: phone) == true {
            note(what, at: now)
        }
    }

    mutating func noteSending(_ need: PushNeed, to phone: String, began: Int, isLongest: Bool, at now: Int) {
        if stories[need]?.go(to: .sending, for: phone) == true {
            note(.sending(need, phone: phone, after: now - began, isLongest: isLongest), at: now)
        }
    }

    mutating func noteWithdrawn(_ need: PushNeed, from phone: String, _ why: PushNews.Withdrawn, at now: Int) {
        if stories[need]?.phases[phone] == .sending {
            _ = stories[need]?.go(to: why == .over ? .done : .new, for: phone)
        }

        note(.withdrawn(need, phone: phone, why), at: now)
    }

    /// Says of what stands no more that it is over, where a phone still waited for it.
    mutating func endStories(without standing: Set<PushNeed>, at now: Int) {
        for (need, story) in stories.sorted(by: { $0.key.began < $1.key.began }) where !standing.contains(need) {
            stories[need] = nil

            if story.isOpen {
                note(.over(need), at: now)
            }
        }
    }

    // MARK: Of an app

    /// Follows which apps count, by the rules of each phone for their kind: the ones a phone has
    /// for one state alone are left out, and what such an app holds is said of each message.
    mutating func noteWhoIsThere(at now: Int) {
        for app in Set(clients.apps.keys).union(there.keys).sorted() {
            guard let client = clients.apps[app] else {
                there[app] = nil

                continue
            }

            var isThere: [String: Int] = [:]

            for phone in phones {
                isThere[phone.phone] = phone.rules.app(of: client.kind).flatMap { client.isActive(until: $0, at: now) }
            }

            let before = there[app] ?? [:]
            let came = isThere.keys.filter { before[$0] == nil }.sorted()
            let went = before.keys.filter { isThere[$0] == nil && phones.map(\.phone).contains($0) }.sorted()

            there[app] = isThere

            if !came.isEmpty {
                note(.isThere(who(app, client, at: now), phones: came), at: now)
            }

            // Phones by whose rules it ended for the same reason at the same moment share a line.
            var left: [(at: Int, why: PushNews.Left, phones: [String])] = []

            for phone in went {
                guard let rules = phones.first(where: { $0.phone == phone })?.rules.app(of: client.kind), let until = before[phone] else {
                    continue
                }

                let (why, moment) = client.whyNot(rules, until: min(until, now))

                if let index = left.firstIndex(where: { $0.why == why && $0.at == moment }) {
                    left[index].phones.append(phone)
                } else {
                    left.append((moment, why, [phone]))
                }
            }

            for (moment, why, phones) in left {
                note(.isNotThere(who(app, client, at: moment), why, phones: phones), at: moment)
            }
        }
    }

    func who(_ app: String, _ client: PushClient, at now: Int) -> PushNews.Who {
        PushNews.Who(app: app, kind: client.kind, sinceInput: client.sinceInput(at: now))
    }

    private func who(_ app: String, session: String, state: PushNeed.State, rules: PushRules, at now: Int) -> PushNews.Who? {
        clients.apps[app].map { client in
            var who = who(app, client, at: now)

            who.isByItsScreen = rules.act(of: client.kind, on: state) == .holdVisible

            return who
        }
    }
}

nonisolated extension PushClient {
    /// How long ago the last input was, by what it said and the time since, or `nil` where it says
    /// none.
    func sinceInput(at now: Int) -> Int? {
        guard case .secondsAgo(let seconds) = word.facts[CatalogClient.idle] else {
            return nil
        }

        return seconds * 1_000 + max(now - word.said, 0)
    }
}
