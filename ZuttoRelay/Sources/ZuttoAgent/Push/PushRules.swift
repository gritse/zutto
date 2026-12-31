//
//  PushRules.swift
//  Zutto Agent
//

import ZuttoRelay

/// The rules of one phone with nothing left out (`CatalogPushRules`): whatever it did not say,
/// or said in words this agent does not know, is as in `CatalogPushRules.usual`, each by itself,
/// and every number is within its limits. Times are in milliseconds.
nonisolated struct PushRules: Equatable, Sendable {
    typealias Act = CatalogPushRules.Act
    typealias Seen = CatalogPushRules.Seen

    /// When an app of a kind counts as active.
    struct App: Equatable, Sendable {
        var active: [CatalogPushRules.App.Entry]
        var silent: Int
        var gone: Int
    }

    private struct State: Equatable, Sendable {
        var wait: Int
        var active: [String: [CatalogPushRules.App.Entry]]
        var longest: Int?
        var acts: [String: Act]
        var seen: [String: Seen]
    }

    /// By the kind of the app. One of a kind that is not here never is active.
    private let apps: [String: App]

    /// How long after the last app that held a message stopped doing so it is sent.
    let settle: Int

    private let states: [PushNeed.State: State]

    /// - Parameter sent: What the phone handed over. Rules that are too long count as none.
    init(_ sent: CatalogPushRules? = nil) {
        let sent = sent.flatMap { $0.fits ? $0 : nil } ?? CatalogPushRules()
        let usual = CatalogPushRules.usual

        settle = Self.milliseconds(sent.settle ?? usual.settle, or: 0, within: CatalogPushRules.settleLimits)

        apps = (usual.apps ?? [:]).merging(sent.apps ?? [:]) { usual, sent in
            CatalogPushRules.App(active: sent.active ?? usual.active, silent: sent.silent ?? usual.silent, gone: sent.gone ?? usual.gone)
        }
        .mapValues { app in
            App(
                active: Self.bounded(app.active ?? []),
                silent: Self.milliseconds(app.silent, or: Self.silentElsewhere, within: CatalogPushRules.silentLimits),
                gone: Self.milliseconds(app.gone, or: Self.goneElsewhere, within: CatalogPushRules.goneLimits)
            )
        }

        states = Dictionary(uniqueKeysWithValues: PushNeed.State.allCases.map { state in
            let usual = usual.states?[state.rawValue]
            let sent = sent.states?[state.rawValue]

            // Word by word: one that is not known leaves the usual one in its place.
            return (state, State(
                wait: Self.milliseconds(sent?.wait ?? usual?.wait, or: 0, within: CatalogPushRules.waitLimits),
                active: (usual?.active ?? [:]).merging(sent?.active ?? [:]) { $1 }.mapValues(Self.bounded),
                longest: (sent?.longest ?? usual?.longest).map { Self.milliseconds($0, or: 0, within: CatalogPushRules.longestLimits) },
                acts: Self.words(usual?.whileActive, sent?.whileActive),
                seen: Self.words(usual?.seen, sent?.seen)
            ))
        })
    }

    /// The limits of a kind the usual rules know nothing of and the phone did not say.
    private static let silentElsewhere = 150
    private static let goneElsewhere = 20

    /// How long a state has to last.
    func wait(for state: PushNeed.State) -> Int {
        states[state]?.wait ?? 0
    }

    /// For how long from its beginning a message about this state is held at most, or `nil` when
    /// that has no end.
    func longest(for state: PushNeed.State) -> Int? {
        states[state]?.longest
    }

    /// When an app of this kind is active, whatever a state says by itself: for the log.
    func app(of kind: String) -> App? {
        apps[kind]
    }

    /// When an app of this kind is active for this state, or `nil` for a kind that never is: by the
    /// state's own conditions, else by the kind's.
    func app(of kind: String, for state: PushNeed.State) -> App? {
        guard let active = states[state]?.active[kind] else {
            return apps[kind]
        }

        var app = apps[kind] ?? App(active: [], silent: Self.silentElsewhere * 1_000, gone: Self.goneElsewhere * 1_000)

        app.active = active

        return app
    }

    /// What an active app of this kind does. One there is no word about holds nothing back.
    func act(of kind: String, on state: PushNeed.State) -> Act {
        states[state]?.acts[kind] ?? .send
    }

    /// What says that the person saw a state at an app of this kind.
    func seen(at kind: String, of state: PushNeed.State) -> Seen {
        states[state]?.seen[kind] ?? .never
    }

    private static func words<Word: RawRepresentable<String>>(_ usual: [String: String]?, _ sent: [String: String]?) -> [String: Word] {
        (usual ?? [:]).compactMapValues(Word.init(rawValue:)).merging((sent ?? [:]).compactMapValues(Word.init(rawValue:))) { $1 }
    }

    private static func bounded(_ entries: [CatalogPushRules.App.Entry]) -> [CatalogPushRules.App.Entry] {
        entries.map { $0.mapValues(bounded) }
    }

    private static func bounded(_ condition: CatalogPushRules.Condition) -> CatalogPushRules.Condition {
        guard case .within(let seconds) = condition else {
            return condition
        }

        return .within(min(max(seconds, CatalogPushRules.withinLimits.lowerBound), CatalogPushRules.withinLimits.upperBound))
    }

    private static func milliseconds(_ seconds: Int?, or other: Int, within limits: ClosedRange<Int>) -> Int {
        min(max(seconds ?? other, limits.lowerBound), limits.upperBound) * 1_000
    }
}
