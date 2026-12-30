//
//  PushDecider.swift
//  Zutto Agent
//

/// Decides which phone is told what, and when: a value that is handed what happened and the
/// moment (`take`), and hands back what is to be done (`PushOrder`). It asks nothing, waits
/// for nothing and knows no clock: when it wants to be asked again though nothing happens
/// is `nextLook`.
///
/// It is the one thing the agent decides by what programs report, and it decides it by the
/// wishes of the phone that asked (`PushWish`) and never by its own.
///
/// | What happens | What follows |
/// |---|---|
/// | A state the phone wants begins, later than the phone wants it, and was not told | It waits until the state lasted as long as the phone says |
/// | The state ends, or the session does | It is dropped, and what is being sent of it withdrawn |
/// | It begins again | It is another need, told anew |
/// | The wait is over and nobody is at the Mac | It is sent |
/// | The wait is over and somebody is at the Mac | It is held, and sent once they left, if it still stands |
/// | Something finished (`done`) before the last input at a Mac | It counts as told: they saw it, and ten tabs that finished meanwhile are no news when they leave |
/// | It finished after that input, and somebody is said to be there | It is held as the rest: they may have got up already. A newer input makes it seen, else it is sent once they are gone |
/// | Somebody comes back while it is tried, or held for another reason | It is withdrawn, and held; what finished before their input counts as told |
/// | The server took it, or it was tried long enough | It counts as told |
/// | The way to the phone changes | What is being sent is withdrawn, and sent the new way |
/// | The agent starts again | What the phone was told is kept: whatever stands and is not in it goes on, however old |
/// | The agent's first half a minute | Everything is held, also what finished: it does not know yet who is there, and would send all that was held |
/// | The machine wakes | As at a start: whoever opened its lid sees the tabs before a Zutto can say that they are there |
/// | A record says no times, as from a holder before 0.1.9 | It counts only from a change this agent saw |
/// | A phone has not asked to be told for 60 days | Everything is held for an hour, and then it is forgotten |
/// | The watch on a holder is lost | Nothing of its session is sent until it is watched again |
///
/// A session counts only when the program's own record is there. A task's record counts
/// while it is blocked, as in the apps (`ProgramStatus`). Of one session a phone is told one
/// thing at a time, the most urgent first, with a pause between two.
///
/// Clocks are set. A moment that is later than now is taken for now, so that nothing waits
/// longer than it would have, and nobody counts as present for longer. Three rare cases are
/// left as they are: something that stood already is told once more, when the clock was set
/// back while no agent ran and set back again before its session was heard; a new need is
/// missed, when the clock was set back and it is what a session not heard until then says
/// first; and what an `idle` program finished is missed, when the clock was set back between
/// its work and its end and the agent then started again.
nonisolated struct PushDecider: Equatable, Sendable {
    /// The least time between two messages to one phone about one session.
    static let pause = 30_000

    /// How long a phone the server knows no way to is kept.
    static let missingLimit = 30 * 24 * 3_600_000

    /// After how long without asking to be told a phone is forgotten. It asks at each
    /// connection, and one whose key for this machine was taken away can never ask again.
    static let askedLimit = 60 * 24 * 3_600_000

    /// How long that has to stand before it counts, so that a clock that went far ahead for a
    /// moment forgets nobody (`forgetWhoStoppedAsking`).
    static let askedLimitStands = 3_600_000

    /// How many Zuttos can say that somebody is there, and for how long each time.
    static let mostZuttos = 16
    static let longestPresence = 600

    /// For how long somebody counts as being at the Mac once the agent started or the machine
    /// woke, in seconds: longer than a Zutto takes to find the new agent and say it, and than
    /// a person who opened the lid takes to touch something.
    static let presenceAtStart = 30

    /// Who says so. No Zutto has this name, which is a UUID.
    static let start = "start"

    /// What is known of a session.
    struct Session: Equatable, Sendable {
        /// The program's records, by their ids.
        var records: [String: PushRecord] = [:]

        /// Whether its holder is watched now.
        var isWatched = true
    }

    /// Somebody at the Mac, as a Zutto said it.
    struct Presence: Equatable, Sendable {
        var until: Int
        let length: Int
    }

    /// One phone and one session.
    struct Pair: Hashable, Sendable {
        let phone: String
        let session: String
    }

    // What it keeps is changed by the value itself alone, in the files beside this one.

    /// The phones and what each was told: what is kept between two runs.
    var phones: [PushWish]

    /// When it wants to be asked again though nothing happens, in milliseconds since 1970,
    /// or `nil`.
    var nextLook: Int?

    var sessions: [String: Session] = [:]
    var presences: [String: Presence] = [:]

    /// When the last input at any Mac was that a Zutto told of, by this machine's clock.
    var lastInput: Int?

    /// What is being sent, and when the last message that arrived did.
    var underWay: [Pair: PushNeed] = [:]
    var sentAt: [Pair: Int] = [:]

    /// Since when each phone wanted a state by a clock that was set back since, by the
    /// phone and the state: for the sessions that were not heard yet.
    var sinceBefore: [String: [String: Int]] = [:]

    /// Since when a phone has not asked for too long, while there is one, in this run and since
    /// the machine last woke.
    var silentSince: Int?

    /// - Parameters:
    ///   - phones: What was kept.
    ///   - sessions: The sessions the catalog has: what a phone was told of others is
    ///     forgotten.
    ///   - now: The moment the agent starts.
    init(phones: [PushWish] = [], sessions: Set<String> = [], at now: Int) {
        self.phones = phones.map { phone in
            var phone = phone

            phone.told = phone.told.filter { sessions.contains($0.key) }

            return phone
        }

        note(presence: Self.presenceAtStart, of: Self.start, at: now)
    }

    /// How many sessions have a program that waits for the person now.
    var waiting: Int {
        sessions.values.filter { session in
            session.records[""] != nil && session.records.values.contains { $0.state == PushNeed.State.blocked.rawValue }
        }.count
    }

    /// Takes what happened.
    ///
    /// - Parameter now: The moment, in milliseconds since 1970.
    /// - Returns: What is to be done, in this order.
    mutating func take(_ happening: PushHappening, at now: Int) -> [PushOrder] {
        var orders: [PushOrder] = []

        followClock(now)

        switch happening {
        case .subscribed(let phone, let states, let delay, let isReachedAnew):
            if isReachedAnew {
                orders += withdraw { $0.phone == phone }
            }

            if let index = phones.firstIndex(where: { $0.phone == phone }) {
                phones[index].change(to: states, delay: delay, at: now)

                // A state that is wanted anew begins by the clock as it is.
                sinceBefore[phone] = sinceBefore[phone]?.filter { phones[index].since[$0.key] == 0 }
            } else {
                phones.append(PushWish(phone: phone, states: states, delay: delay, at: now))
            }

        case .unsubscribed(let phone):
            orders += forget(phone)

        case .reported(let session, let records):
            hear(records, of: session, at: now)

        case .watchLost(let session):
            sessions[session]?.isWatched = false

        case .ended(let session):
            orders += end(session)

        case .present(let zutto, let seconds, let idle):
            note(presence: seconds, of: zutto, at: now)

            if zutto != Self.start {
                lastInput = max(lastInput ?? .min, now - idle * 1_000)
            }

        case .woke:
            note(presence: Self.presenceAtStart, of: Self.start, at: now)

            // The clock may just have gone ahead, which looks the same.
            silentSince = nil

        case .answered(let need, let phone, let outcome):
            orders += take(outcome, of: need, for: phone, at: now)

        case .timePassed:
            break
        }

        orders += forgetWhoStoppedAsking(at: now) + look(at: now)

        if let silentSince {
            nextLook = min(nextLook ?? .max, silentSince + Self.askedLimitStands)
        }

        return orders
    }
}
