//
//  PushRulesTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// The rules with nothing left out: each value the phone did not say, or said wrong, is the
/// usual one, and the others beside it are the phone's.
struct PushRulesTests {
    private typealias Sent = CatalogPushRules

    @Test func noRulesAreTheUsualOnes() {
        let rules = PushRules()

        #expect(rules == PushRules(.usual))
        #expect(rules == PushRules(Sent()))
        #expect(rules.settle == 10_000)
        #expect(rules.app(of: "mac", for: .done) == PushRules.App(active: [["idle": .within(120)]], silent: 150_000, gone: 20_000))
        #expect(rules.app(of: "iphone", for: .done) == PushRules.App(active: [["front": .isSo(true)]], silent: 60_000, gone: 20_000))
        #expect(rules.app(of: "ipad", for: .done) == nil)

        for state in PushNeed.State.allCases {
            #expect(rules.wait(for: state) == 10_000)
            #expect(rules.act(of: "mac", on: state) == .hold)
            #expect(rules.act(of: "iphone", on: state) == .holdVisible)
            #expect(rules.act(of: "ipad", on: state) == .send)
            #expect(rules.seen(at: "mac", of: state) == (state == .done ? .input : .never))
            #expect(["iphone", "android"].allSatisfy { rules.seen(at: $0, of: state) == .visible && rules.act(of: $0, on: state) == .holdVisible })
            #expect(rules.seen(at: "ipad", of: state) == .never)
        }
    }

    @Test func eachValueIsLeftOutByItself() {
        let rules = PushRules(Sent(
            apps: ["mac": Sent.App(silent: 40), "ipad": Sent.App(active: [["front": .isSo(true)]])],
            states: ["done": Sent.State(wait: 3, whileActive: ["mac": .drop], seen: ["iphone": .never])]
        ))

        #expect(rules.settle == 10_000)
        #expect(rules.app(of: "mac", for: .done) == PushRules.App(active: [["idle": .within(120)]], silent: 40_000, gone: 20_000))
        #expect(rules.app(of: "ipad", for: .done) == PushRules.App(active: [["front": .isSo(true)]], silent: 150_000, gone: 20_000))
        #expect(rules.wait(for: .done) == 3_000)
        #expect(rules.wait(for: .blocked) == 10_000)
        #expect(rules.act(of: "mac", on: .done) == .drop)
        #expect(rules.act(of: "iphone", on: .done) == .holdVisible)
        #expect(rules.act(of: "mac", on: .blocked) == .hold)
        #expect(rules.seen(at: "mac", of: .done) == .input)
        #expect(rules.seen(at: "iphone", of: .done) == .never)
    }

    @Test func wordThatIsNotKnownIsTheUsualOne() {
        var sent = Sent(states: ["done": Sent.State(whileActive: ["mac": .drop, "iphone": .send], seen: ["mac": .never])])

        sent.states?["done"]?.whileActive?["mac"] = "whisper"
        sent.states?["done"]?.seen?["mac"] = "glance"
        // Of a kind without a usual one it holds nothing back.
        sent.states?["done"]?.whileActive?["ipad"] = "whisper"

        let rules = PushRules(sent)

        #expect(rules.act(of: "mac", on: .done) == .hold)
        #expect(rules.act(of: "iphone", on: .done) == .send)
        #expect(rules.act(of: "ipad", on: .done) == .send)
        #expect(rules.seen(at: "mac", of: .done) == .input)
    }

    @Test func numbersAreKeptWithinTheirLimits() {
        func rules(_ number: Int) -> PushRules {
            PushRules(Sent(
                apps: ["mac": Sent.App(active: [["idle": .within(number)]], silent: number, gone: number)],
                settle: number,
                states: ["done": Sent.State(wait: number)]
            ))
        }

        #expect(rules(-5).app(of: "mac", for: .done) == PushRules.App(active: [["idle": .within(10)]], silent: 30_000, gone: 0))
        #expect(rules(-5).settle == 0)
        #expect(rules(-5).wait(for: .done) == 0)
        #expect(rules(100_000).app(of: "mac", for: .done) == PushRules.App(active: [["idle": .within(3_600)]], silent: 600_000, gone: 600_000))
        // Half an hour, and an hour at most, for how long it has to last and what follows somebody
        // who left.
        #expect(rules(1_800).settle == 1_800_000)
        #expect(rules(1_800).wait(for: .done) == 1_800_000)
        #expect(rules(.max).settle == 3_600_000)
        #expect(rules(.max).wait(for: .done) == 3_600_000)
        #expect(rules(.min).wait(for: .done) == 0)
        #expect(rules(1_800).app(of: "mac", for: .done)?.active == [["idle": .within(1_800)]])
    }

    /// What an app counts by can be another thing for one state; how long it counts without a word is
    /// the app's.
    @Test func stateHasConditionsOfItsOwn() {
        let front: [Sent.App.Entry] = [["idle": .within(5_000), "front": .isSo(true)]]
        let rules = PushRules(Sent(
            apps: ["mac": Sent.App(silent: 40)],
            states: ["blocked": Sent.State(active: ["mac": front, "ipad": [["front": .isSo(true)]], "iphone": []])]
        ))

        #expect(rules.app(of: "mac", for: .blocked) == PushRules.App(active: [["idle": .within(3_600), "front": .isSo(true)]], silent: 40_000, gone: 20_000))
        #expect(rules.app(of: "mac", for: .done) == PushRules.App(active: [["idle": .within(120)]], silent: 40_000, gone: 20_000))
        #expect(rules.app(of: "iphone", for: .blocked)?.active == [])
        #expect(rules.app(of: "iphone", for: .error)?.active == [["front": .isSo(true)]])
        // A kind that only a state names.
        #expect(rules.app(of: "ipad", for: .blocked) == PushRules.App(active: [["front": .isSo(true)]], silent: 150_000, gone: 20_000))
        #expect(rules.app(of: "ipad", for: .done) == nil)
    }

    @Test func messageIsHeldWithoutAnEndUnlessThePhoneSaysOne() {
        func longest(_ seconds: Int?) -> Int? {
            PushRules(Sent(states: ["done": Sent.State(longest: seconds)])).longest(for: .done)
        }

        #expect(PushNeed.State.allCases.allSatisfy { PushRules().longest(for: $0) == nil })
        #expect(longest(nil) == nil)
        #expect(longest(900) == 900_000)
        #expect(longest(-1) == 0)
        #expect(longest(.max) == 86_400_000)
    }

    /// An empty list says that the kind never counts, and an empty entry that it always does.
    @Test func emptyIsNotLeftOut() {
        #expect(PushRules(Sent(apps: ["mac": Sent.App(active: [])])).app(of: "mac", for: .done)?.active == [])
        #expect(PushRules(Sent(apps: ["mac": Sent.App(active: [[:]])])).app(of: "mac", for: .done)?.active == [[:]])
    }

    @Test func rulesThatAreTooLongAreNone() {
        let long = Sent(settle: 1, states: ["done": Sent.State(wait: 1, seen: [String(repeating: "k", count: 5_000): .never])])

        #expect(PushRules(long) == PushRules())

        let wish = PushWish(phone: "P", states: ["done"], rules: long, at: 0)

        #expect(wish.sent == nil)
        #expect(PushWish(phone: "P", states: ["done"], rules: Sent(settle: 1), at: 0).sent == Sent(settle: 1))
    }
}
