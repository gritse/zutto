//
//  PushClients.swift
//  Zutto Agent
//

import ZuttoRelay

/// What an app said of itself in one word (`CatalogClient`), as the agent keeps it.
///
/// When a word arrives says how long the app counts as active, and nothing of what was seen by it:
/// it can have been under way for a while (`PushHeard`).
nonisolated struct PushWord: Equatable, Sendable {
    /// Why an app went.
    enum Away: Equatable, Sendable {
        case quit
        case sleep
    }

    let facts: [String: CatalogClient.Fact]
    let visible: Set<String>
    let heard: PushHeard
    let away: Away?

    /// When it arrived.
    let said: Int
}

/// One app: the word it goes by, and the connections over which it speaks.
///
/// An app says the same on each connection it has: it has two while a machine is listed under two
/// names, and an old one can be open here long after its way died. **The newest one speaks for
/// it**, as a word on an older one can have been under way since before. But when the newest says
/// nothing for a while (`hush`) and an older one goes on speaking, that way is dead, and the older one
/// speaks for the app. A newer one that ended with a goodbye keeps the older ones quiet for as long
/// after it, as what arrives on them just then is from before it. One that ended without does not:
/// the person may go on, which is said on the older one alone.
nonisolated struct PushClient: Equatable, Sendable {
    /// After how long without a word a newer connection does not keep an older one from speaking:
    /// longer than a word can have been under way, as an app gives a connection up on which nothing
    /// came for sixteen seconds; and short enough that what is known of the last input does not
    /// run out meanwhile, as an app that is used speaks every twenty seconds.
    static let hush = 30_000

    /// A connection that ended: when, and when it was last spoken on.
    private struct Lost: Equatable, Sendable {
        let at: Int
        let spoke: Int
    }

    let kind: String

    /// What it goes by.
    private(set) var word: PushWord

    /// The last word on each connection that is open, by its number.
    private(set) var connections: [Int: PushWord]

    private var lost: Lost?

    /// The connections that ended a moment ago behind a goodbye, with when that was said.
    private var goodbyes: [Int: Int] = [:]

    init(kind: String, word: PushWord, on connection: Int) {
        self.kind = kind
        self.word = word
        connections = [connection: word]
    }

    /// Takes a word on a connection, in place of all it said there before.
    mutating func take(_ word: PushWord, on connection: Int) {
        goodbyes = goodbyes.filter { word.said - $0.value < Self.hush }

        let isKept = connections.contains { $0.key > connection && word.said - $0.value.said < Self.hush }
            || goodbyes.contains { $0.key > connection }

        connections[connection] = word

        if !isKept {
            self.word = word
        }
    }

    /// A connection ended. What was said on another one after the last word on this one counts
    /// from now on, but after a goodbye only what was said long after it: just behind it comes
    /// what was said before.
    mutating func hangUp(_ connection: Int, at now: Int) {
        guard let last = connections.removeValue(forKey: connection) else {
            return
        }

        if last.away != nil {
            goodbyes[connection] = last.said
        }

        if lost.map({ $0.spoke <= last.said }) ?? true {
            lost = Lost(at: now, spoke: last.said)
        }

        if let next = connections.max(by: { $0.key < $1.key })?.value, last == word,
           word.away == nil ? next.said > word.said : next.said - word.said >= Self.hush {
            word = next
        }
    }

    /// Until when the app is active by a phone's rules, or `nil` when it is not at this moment:
    /// one of the conditions holds, it spoke lately on a connection that is there, or was a moment
    /// ago, and it did not say that it goes. A number among the facts goes on counting.
    func isActive(until rules: PushRules.App, at now: Int) -> Int? {
        guard word.away == nil, let holds = Self.holds(rules.active, for: word.facts) else {
            return nil
        }

        let open = connections.values.map(\.said).max().map { $0 + rules.silent } ?? .min
        let closed = lost.map { min($0.at + rules.gone, $0.spoke + rules.silent) } ?? .min
        let until = min(word.said + holds, max(open, closed))

        return until > now ? until : nil
    }

    /// Why it does not count any more by these rules, and since when, for the log: nothing goes by
    /// it.
    ///
    /// - Parameter until: Until when it did, as far as was known then.
    func whyNot(_ rules: PushRules.App, until: Int) -> (PushNews.Left, since: Int) {
        switch word.away {
        case .quit: return (.quit, word.said)
        case .sleep: return (.slept, word.said)
        case nil: break
        }

        guard let holds = Self.holds(rules.active, for: word.facts) else {
            let idle = sinceInput(at: word.said)
            let isUnused = idle.map { idle in
                var facts = word.facts

                facts[CatalogClient.idle] = .secondsAgo(0)

                return idle > 0 && Self.holds(rules.active, for: facts) != nil
            } ?? false

            // It ran out before this word came, which only says so, too.
            let ago = max(word.said - until, 0)

            return isUnused ? (.idle(max((idle ?? 0) - ago, 0)), word.said - ago) : (.facts, word.said)
        }

        guard word.said + holds > until else {
            return (.idle(sinceInput(at: until) ?? 0), until)
        }

        // The limit that held out the longest is the one that ended it (`isActive`).
        let heard = connections.values.map(\.said).max()

        guard let lost, min(lost.at + rules.gone, lost.spoke + rules.silent) >= heard.map({ $0 + rules.silent }) ?? .min else {
            return (.silent(until - (heard ?? word.said)), until)
        }

        return (lost.at + rules.gone <= lost.spoke + rules.silent ? .lost(until - lost.at) : .silent(until - lost.spoke), until)
    }

    /// Whether the person saw something by this app, which the agent told as this report of its:
    /// judged by the word it goes by, as things were then. That it went, or was lost, takes
    /// nothing back.
    ///
    /// What was on its screen counts when the app had heard of it as it said so, and an input when
    /// the app had heard of it as the input was made.
    func saw(_ report: Int, of session: String, by seen: PushRules.Seen, rules: PushRules.App) -> Bool {
        guard Self.holds(rules.active, for: word.facts) != nil else {
            return false
        }

        let wasOnTheScreen = word.visible.contains(session)
        let hadHeardAtTheInput = word.heard.input.map { $0 >= report } ?? false

        switch seen {
        case .input: return hadHeardAtTheInput
        case .visible: return wasOnTheScreen && word.heard.now.map { $0 >= report } ?? false
        case .inputVisible: return wasOnTheScreen && hadHeardAtTheInput
        case .never: return false
        }
    }

    /// Whether the app was active while it had heard of what the agent told as this report of its,
    /// judged as `saw` is: a goodbye says so, too, and that the app went takes nothing back.
    func wasThere(for report: Int, rules: PushRules.App) -> Bool {
        Self.holds(rules.active, for: word.facts) != nil && word.heard.now.map { $0 >= report } ?? false
    }

    /// For how long from the word on one of the entries holds, or `nil` when none did even then.
    private static func holds(_ entries: [CatalogPushRules.App.Entry], for facts: [String: CatalogClient.Fact]) -> Int? {
        entries.compactMap { entry -> Int? in
            var shortest = Int.max / 2

            for (name, condition) in entry {
                switch (condition, facts[name]) {
                case (.isSo(let wanted), .flag(let flag)) where wanted == flag:
                    continue

                case (.within(let limit), .secondsAgo(let seconds)) where seconds < limit:
                    shortest = min(shortest, (limit - seconds) * 1_000)

                default:
                    return nil
                }
            }

            return shortest
        }
        .max()
    }
}

/// What an app had heard of what programs report, as the numbers the agent gave those reports: when
/// it said something, and when the last input at its computer was made. `nil` for nothing.
nonisolated struct PushHeard: Equatable, Sendable {
    var now: Int?
    var input: Int?
}

/// The apps that say something of themselves to the agent, each by its own id: a value, which
/// the decider keeps (`PushDecider`). Nothing of it is written anywhere. An app is the same one
/// over every connection it makes.
nonisolated struct PushClients: Equatable, Sendable {
    /// How many are kept.
    static let most = 16

    private(set) var apps: [String: PushClient] = [:]

    /// Takes what an app says, in place of all it said before.
    ///
    /// - Parameter connection: The number of the connection it is said on: one that was made later
    ///   has a higher one.
    mutating func take(_ client: CatalogClient, of app: String, kind: String, heard: PushHeard = PushHeard(), on connection: Int, at now: Int) {
        let word = PushWord(
            facts: client.facts,
            visible: Set(client.visible),
            heard: heard,
            away: client.away.map { $0 == CatalogClient.sleep ? .sleep : .quit },
            said: now
        )

        if apps[app]?.kind == kind {
            apps[app]?.take(word, on: connection)
        } else {
            apps[app] = PushClient(kind: kind, word: word, on: connection)
        }

        if apps.count > Self.most, let last = apps.filter({ $0.key != app }).min(by: Self.goes) {
            apps[last.key] = nil
        }
    }

    /// A connection ended.
    mutating func hangUp(_ connection: Int, at now: Int) {
        for app in apps.keys {
            apps[app]?.hangUp(connection, at: now)
        }
    }

    /// Which of two goes first when there are too many: one without a connection, then the one
    /// heard longest ago.
    private static func goes(_ one: (key: String, value: PushClient), before other: (key: String, value: PushClient)) -> Bool {
        let (oneIsThere, otherIsThere) = (!one.value.connections.isEmpty, !other.value.connections.isEmpty)

        guard oneIsThere == otherIsThere else {
            return !oneIsThere
        }

        return (one.value.word.said, one.key) < (other.value.word.said, other.key)
    }
}
