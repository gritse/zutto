//
//  PushWorldEar.swift
//  ZuttoAgentTests
//

@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// What an agent heard of the apps, with what the agent does not know: when each word was really
/// said, and on which connection the app is alive. By that it says who certainly holds a message
/// now, and who may, which is all that the decider's way of choosing between two connections can
/// come to. Everything is in seconds.
nonisolated struct PushWorldEar {
    struct Heard {
        let client: CatalogClient
        let kind: String
        let connection: Int

        /// When the app said it, and when it arrived.
        let said: Int
        let at: Int

        /// Whether the agent has nothing newer to go by, and no reason to doubt this: it came on
        /// the newest connection the agent has of the app, or the newer ones were silent for long.
        let isCertain: Bool
    }

    /// How long a newer connection has to be silent for an older one to be believed for certain:
    /// more than the decider wants.
    private static let silence = 32

    private var words: [String: [Heard]] = [:]

    /// The connections that are open for all the agent knows, by the app, with when each was last
    /// heard, and those that ended.
    private var open: [String: [Int: Int]] = [:]
    private var closed: [Int: Int] = [:]

    /// When each connection of an app was last heard, also of those that ended behind a goodbye: for
    /// a while they keep an older one from being believed.
    private var spoken: [String: [Int: Int]] = [:]
    private var goodbyes: Set<Int> = []

    /// When the last connection of each app ended that did: an app counts for a while after it,
    /// whichever had spoken for it.
    private var ended: [String: Int] = [:]

    /// - Returns: The word as it is known now.
    @discardableResult
    mutating func hear(_ client: CatalogClient, of app: String, kind: String, on connection: Int, said: Int, at now: Int) -> Heard {
        let newer = (spoken[app] ?? [:]).filter { $0.key > connection }
        let last = words[app]?.last
        let isCertain = newer.values.allSatisfy { now - $0 >= Self.silence } && (last.map { $0.said <= said } ?? true)
        let heard = Heard(client: client, kind: kind, connection: connection, said: said, at: now, isCertain: isCertain)

        open[app, default: [:]][connection] = now
        spoken[app, default: [:]][connection] = now

        if client.away == nil {
            goodbyes.remove(connection)
        } else {
            goodbyes.insert(connection)
        }

        // What was said before a word that is believed for certain, and arrived before it, is over.
        words[app] = (isCertain ? [] : words[app] ?? []) + [heard]

        return heard
    }

    mutating func hangUp(_ connection: Int, at now: Int) {
        for app in open.keys where open[app]?.removeValue(forKey: connection) != nil {
            closed[connection] = now
            ended[app] = now

            if !goodbyes.contains(connection) {
                spoken[app]?[connection] = nil
            }
        }
    }

    /// The connections of an app that are open for all the agent knows.
    func openConnections(of app: String) -> [Int] {
        (open[app] ?? [:]).keys.sorted()
    }

    /// Whether a newer connection of an app ended so lately that an older one may not be believed.
    func isKeptQuiet(_ connection: Int, of app: String, at now: Int) -> Bool {
        (spoken[app] ?? [:]).contains { $0.key > connection && open[app]?[$0.key] == nil && now - $0.value < Self.silence }
    }

    /// Whether an app certainly does this now with a message about a tab.
    func does(_ acts: [String], about session: String, _ state: PushWorldRules.State, at now: Int) -> Bool {
        words.contains { _, all in
            guard all.count == 1, let word = all.first, word.isCertain, word.client.away == nil else {
                return false
            }

            let kind = state.kind(word.kind)

            guard Self.does(acts, about: session, kind, word.client), now < word.at + kind.silent else {
                return false
            }

            return closed[word.connection].map { now < $0 + kind.gone } ?? true && kind.counts(word.client, after: now - word.at)
        }
    }

    /// Whether one may, however the agent chooses among the words it has, and by whichever
    /// connection it takes the app to be there.
    func mayDo(_ acts: [String], about session: String, _ state: PushWorldRules.State, at now: Int) -> Bool {
        words.contains { app, all in
            guard let name = all.last?.kind else {
                return false
            }

            let kind = state.kind(name)
            let last = max(open[app]?.values.max() ?? .min, all.last?.at ?? .min)
            let gone = ended[app].map { $0 + kind.gone } ?? .min

            guard now <= gone || (open[app]?.isEmpty == false && now <= last + kind.silent) else {
                return false
            }

            return all.contains { word in
                word.client.away == nil && Self.does(acts, about: session, kind, word.client) && kind.counts(word.client, after: max(now - word.at - 1, 0))
            }
        }
    }

    private static func does(_ acts: [String], about session: String, _ kind: PushWorldRules.Kind, _ client: CatalogClient) -> Bool {
        acts.contains(kind.act) && (kind.act != "hold_visible" || client.visible.contains(session))
    }
}
