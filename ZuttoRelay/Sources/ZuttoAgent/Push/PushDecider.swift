//
//  PushDecider.swift
//  Zutto Agent
//

import ZuttoRelay

/// Decides which phone is told what, and when: a value that is handed what happened and the
/// moment (`take`), and hands back what is to be done (`PushOrder`). It asks nothing, waits
/// for nothing and knows no clock: when it wants to be asked again though nothing happens
/// is `nextLook`.
///
/// It is the one thing the agent decides by what programs report. Apps say facts about
/// themselves (`PushClients`), the phone says the rules (`PushRules`), and this alone puts the
/// two together.
///
/// Of each phone and each thing that stands, in this order:
///
/// | Question | What follows |
/// |---|---|
/// | Does the phone want it, did it begin later than the phone wants it, and was it not told? | Else nothing |
/// | Was it seen? An app says so by an input, or by having had the tab on its screen, once it had heard of it | It counts as told, and what is being sent of it is withdrawn |
/// | Does an app have it dropped that was active as it had heard of it? | The same, also before it lasted as long as the phone says |
/// | Does an active app hold it, or is it the agent's first half a minute, or that after a wake? | It is held, and what is being sent of it is withdrawn |
/// | Did an app hold it until now? | It waits a while longer (`settle`), as they may come back; not when the computer went to sleep |
/// | Was it held for as long as the phone says at most (`longest`)? | It is not held any more, whoever is there |
/// | Did it last as long as the phone says, and is it free? | It is sent, one at a time of each session |
///
/// And with that:
///
/// | What happens | What follows |
/// |---|---|
/// | The state ends, or the session does | It is dropped, and what is being sent of it withdrawn |
/// | It begins again | It is another need, told anew |
/// | The server took it, or it was tried long enough | It counts as told |
/// | The way to the phone changes | What is being sent is withdrawn, and sent the new way |
/// | The agent starts again | What the phone was told is kept: whatever stands and is not in it goes on, however old |
/// | The agent's first half a minute | Everything is held: no app could say yet that it is there, and all that was held would be sent. What was seen counts already |
/// | The machine wakes | As at a start: whoever opened its lid sees the tabs before an app can say that they are there |
/// | A record says no times, as from a holder before 0.1.9 | It counts only from a change this agent saw |
/// | A phone has not asked to be told for 60 days | Everything is held for an hour, and then it is forgotten |
/// | The watch on a holder is lost | Nothing of its session is sent until it is watched again |
///
/// A session counts only when the program's own record is there. A task's record counts
/// while it is blocked, as in the apps (`ProgramStatus`). Of one session a phone is told one
/// thing at a time, the most urgent first, with a pause between two.
///
/// Clocks are set. Everything that waits, and who is there, goes by one that cannot be
/// (`PushMoment.steady`), and so does when something began, once it was heard: how old it is
/// by then is the one thing the other clock is asked. Some rare cases are
/// left as they are: something that stood already is told once more, when the clock was set
/// back while no agent ran and set back again before its session was heard; a new need is
/// missed, when the clock was set back and it is what a session not heard until then says
/// first; what a program finished or failed with before it went on, to `idle` or to another
/// outcome, is missed, when the clock was set back since a time at which it worked or was blocked
/// and the agent then started again; and when the clock was set after
/// something began and the agent then started again, that is as much older or younger than it
/// is, and what ended long ago can seem to stand.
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

    /// For how long everything is held once the agent started or the machine woke: longer than
    /// an app takes to find the new agent and say that it is there, and than a person who opened
    /// the lid takes to touch something.
    static let quietAtStart = 30_000

    /// What is known of a session.
    struct Session: Equatable, Sendable {
        /// The program's records, by their ids.
        var records: [String: PushRecord] = [:]

        /// Whether its holder is watched now.
        var isWatched = true
    }

    /// One phone and one session.
    struct Pair: Hashable, Sendable {
        let phone: String
        let session: String
    }

    // What it keeps is changed by the value itself alone, in the files beside this one.

    /// The phones and what each was told: what is kept between two runs.
    var phones: [PushWish]

    /// When it wants to be asked again though nothing happens, by the steady clock
    /// (`PushMoment.steady`), or `nil`. Every other moment here is by that one too, if it does
    /// not say otherwise.
    var nextLook: Int?

    var sessions: [String: Session] = [:]

    /// How many reports of programs it took in this run: which one something was told by is what
    /// says whether an app had heard of it.
    var reports = 0

    /// The apps that say something of themselves, and what each message is held by.
    var clients = PushClients()
    var holds: [Pair: [PushNeed: PushHold]] = [:]

    /// Until when everything is held after the start, or after a wake.
    var quietUntil: Int

    /// What is being sent, and when the last message that arrived did.
    var underWay: [Pair: PushNeed] = [:]
    var sentAt: [Pair: Int] = [:]

    /// Since when each phone wanted a state by a clock that was set back since, by the
    /// phone and the state: for the sessions that were not heard yet.
    var sinceBefore: [String: [String: Int]] = [:]

    /// Why each thing was decided, for the log (`takeNews`): what there is to say, what was said of
    /// each need, and which apps count, for which phones and until when. Nothing goes by it.
    var news: [PushNews]
    var stories: [PushNeed: PushStory] = [:]
    var there: [String: [String: Int]] = [:]

    /// When this agent started and when a phone first asked it, and whose rules were too long: for the
    /// log as well.
    let started: Int
    var knownSince: [String: Int] = [:]
    var tooLong: Set<String> = []

    /// Since when a phone has not asked for too long, while there is one, in this run and since
    /// the machine last woke.
    var silentSince: Int?

    /// - Parameters:
    ///   - phones: What was kept.
    ///   - sessions: The sessions the catalog has: what a phone was told of others is
    ///     forgotten.
    ///   - now: The moment the agent starts.
    init(phones: [PushWish] = [], sessions: Set<String> = [], at now: PushMoment) {
        quietUntil = now.steady + Self.quietAtStart
        started = now.steady
        news = [PushNews(at: now.steady, what: .started)]
        self.phones = phones.map { phone in
            var phone = phone

            phone.told = phone.told.filter { sessions.contains($0.key) }

            return phone
        }
    }

    /// How many sessions have a program that waits for the person now.
    var waiting: Int {
        sessions.values.filter { session in
            session.records[""] != nil && session.records.values.contains { $0.state == PushNeed.State.blocked.rawValue }
        }.count
    }

    /// Takes what happened.
    ///
    /// - Returns: What is to be done, in this order.
    mutating func take(_ happening: PushHappening, at moment: PushMoment) -> [PushOrder] {
        let now = moment.steady
        var orders: [PushOrder] = []

        followClock(moment.wall)
        passHolds(to: now)

        switch happening {
        case .subscribed(let phone, let states, let rules, let isReachedAnew):
            if isReachedAnew {
                orders += withdraw(.otherwiseReached, at: now) { $0.phone == phone }
            }

            let before = phones.first { $0.phone == phone }

            if let index = phones.firstIndex(where: { $0.phone == phone }) {
                phones[index].change(to: states, rules: rules, at: moment.wall)

                // A state that is wanted anew begins by the clock as it is.
                sinceBefore[phone] = sinceBefore[phone]?.filter { phones[index].since[$0.key] == 0 }
            } else {
                phones.append(PushWish(phone: phone, states: states, rules: rules, at: moment.wall))
            }

            noteAsked(phone, before: before, areTooLong: rules?.fits == false, at: now)

        case .unsubscribed(let phone):
            orders += forget(phone, at: now)

        case .reported(let session, let records):
            reports += 1
            hear(records, of: session, at: moment)

        case .watchLost(let session):
            sessions[session]?.isWatched = false

        case .ended(let session):
            orders += end(session, at: now)

        case .said(let client, let app, let kind, let heard, let connection):
            clients.take(client, of: app, kind: kind, heard: heard, on: connection, at: now)

        case .hungUp(let connection):
            clients.hangUp(connection, at: now)

        case .woke:
            quietUntil = now + Self.quietAtStart
            note(.woke, at: now)

            // The clock may just have gone ahead, which looks the same.
            silentSince = nil

        case .answered(let need, let phone, let outcome):
            orders += take(outcome, of: need, for: phone, at: moment)

        case .timePassed:
            break
        }

        orders += forgetWhoStoppedAsking(at: moment) + look(at: moment)

        if let silentSince {
            nextLook = min(nextLook ?? .max, silentSince + Self.askedLimitStands)
        }

        return orders
    }
}
