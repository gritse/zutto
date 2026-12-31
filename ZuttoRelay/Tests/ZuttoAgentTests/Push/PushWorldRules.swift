//
//  PushWorldRules.swift
//  ZuttoAgentTests
//

@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// A phone's rules as the played world reads them, straight from what the phone says
/// (`CatalogPushRules`) and with a reading of its own of what is left out. Everything is in seconds.
nonisolated struct PushWorldRules {
    typealias Entry = CatalogPushRules.App.Entry

    /// What an app of one kind does about one state.
    struct Kind {
        let entries: [Entry]
        let silent: Int
        let gone: Int
        let act: String
        let seen: String

        /// Whether an app counts so many seconds after it said this.
        func counts(_ client: CatalogClient, after age: Int = 0) -> Bool {
            entries.contains { entry in
                entry.allSatisfy { name, condition in
                    switch (condition, client.facts[name]) {
                    case (.isSo(let wanted), .flag(let flag)): wanted == flag
                    case (.within(let limit), .secondsAgo(let ago)): ago + age < limit
                    default: false
                    }
                }
            }
        }
    }

    struct State {
        let wait: Int
        let longest: Int?
        let kinds: [String: Kind]

        func kind(_ kind: String) -> Kind {
            kinds[kind] ?? Kind(entries: [], silent: 0, gone: 0, act: "send", seen: "never")
        }
    }

    let sent: CatalogPushRules
    let settle: Int

    private let blocked: State
    private let error: State
    private let done: State

    init(sent: CatalogPushRules) {
        self.sent = sent
        settle = sent.settle ?? 10
        blocked = Self.state("blocked", in: sent)
        error = Self.state("error", in: sent)
        done = Self.state("done", in: sent)
    }

    func state(_ name: String) -> State {
        name == "blocked" ? blocked : name == "error" ? error : done
    }

    private static func state(_ name: String, in sent: CatalogPushRules) -> State {
        let state = sent.states?[name]

        func kind(_ kind: String) -> Kind {
            let app = sent.apps?[kind]
            let isMac = kind == CatalogClient.mac

            return Kind(
                entries: state?.active?[kind] ?? app?.active ?? CatalogPushRules.usual.apps?[kind]?.active ?? [],
                silent: app?.silent ?? (isMac ? 150 : 60),
                gone: app?.gone ?? 20,
                act: state?.whileActive?[kind] ?? (isMac ? "hold" : "hold_visible"),
                seen: state?.seen?[kind] ?? (!isMac ? "visible" : name == "done" ? "input" : "never")
            )
        }

        let kinds = [CatalogClient.mac, CatalogClient.iphone, CatalogClient.android].map { ($0, kind($0)) }

        return State(wait: state?.wait ?? 10, longest: state?.longest, kinds: Dictionary(uniqueKeysWithValues: kinds))
    }

    /// Rules drawn at random for a Mac and a phone of this kind: each thing now and then other than
    /// usual.
    static func drawn(for phone: String, with numbers: inout PushNumbers) -> PushWorldRules {
        func entries(_ kind: String) -> [Entry] {
            if kind == phone {
                return numbers.one(of: [[["front": .isSo(true)]], [["front": .isSo(true)]], [], [[:]]])
            }

            return numbers.one(of: [
                [["idle": .within(numbers.one(of: [30, 60, 120, 240]))]],
                [["idle": .within(120), "front": .isSo(true)]],
                [["idle": .within(40)], ["idle": .within(200), "front": .isSo(true)]],
                [["front": .isSo(true)]],
                [],
            ])
        }

        var rules = CatalogPushRules(settle: numbers.number(0...40), states: [:])

        for state in ["blocked", "error", "done"] {
            var drawn = CatalogPushRules.State(wait: numbers.number(0...40))

            if numbers.isOnce(in: 4) {
                drawn.longest = numbers.one(of: [0, 45, 200, 900])
            }

            for kind in [CatalogClient.mac, phone] {
                if numbers.isOnce(in: 4) {
                    drawn.active = (drawn.active ?? [:]).merging([kind: entries(kind)]) { $1 }
                }

                if numbers.isOnce(in: 3) {
                    drawn.whileActive = (drawn.whileActive ?? [:]).merging([kind: numbers.one(of: ["hold", "hold_visible", "send", "drop"])]) { $1 }
                }

                if numbers.isOnce(in: 3) {
                    drawn.seen = (drawn.seen ?? [:]).merging([kind: numbers.one(of: ["input", "visible", "input_visible", "never"])]) { $1 }
                }
            }

            rules.states?[state] = drawn
        }

        for kind in [CatalogClient.mac, phone] where numbers.isOnce(in: 3) {
            rules.apps = (rules.apps ?? [:]).merging([kind: CatalogPushRules.App(
                active: numbers.isOnce(in: 2) ? entries(kind) : nil,
                silent: numbers.one(of: [70, 150, 200]),
                gone: numbers.number(0...60)
            )]) { $1 }
        }

        return PushWorldRules(sent: rules)
    }
}
