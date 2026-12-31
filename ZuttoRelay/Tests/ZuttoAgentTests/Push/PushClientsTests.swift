//
//  PushClientsTests.swift
//  ZuttoAgentTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// What apps say of themselves, over which connection, and until when that has one count as
/// active. Moments are whole seconds here.
struct PushClientsTests {
    private static let mac = PushRules.App(active: [["idle": .within(120)]], silent: 150_000, gone: 20_000)

    private static func client(idle: Int = 0, away: String? = nil) -> CatalogClient {
        CatalogClient(facts: ["idle": .secondsAgo(idle)], away: away)
    }

    /// Until when the app is active, as a second.
    private static func until(_ clients: PushClients, _ app: String = "a", rules: PushRules.App = mac, at second: Int) -> Int? {
        clients.apps[app]?.isActive(until: rules, at: second * 1_000).map { $0 / 1_000 }
    }

    @Test func numberGoesOnCounting() {
        var clients = PushClients()

        clients.take(Self.client(idle: 30), of: "a", kind: "mac", on: 1, at: 1_000_000)
        #expect(Self.until(clients, at: 1_000) == 1_090)
        #expect(Self.until(clients, at: 1_089) == 1_090)
        #expect(Self.until(clients, at: 1_090) == nil)
        clients.take(Self.client(idle: 119), of: "a", kind: "mac", on: 1, at: 1_000_000)
        #expect(Self.until(clients, at: 1_000) == 1_001)
        clients.take(Self.client(idle: 120), of: "a", kind: "mac", on: 1, at: 1_000_000)
        #expect(Self.until(clients, at: 1_000) == nil)
    }

    /// One of the entries is enough, with all that is in it.
    @Test func entriesAreAlternatives() {
        let rules = PushRules.App(active: [["idle": .within(60), "front": .isSo(true)], ["call": .isSo(true), "idle": .within(100)]], silent: 150_000, gone: 0)

        func until(_ facts: [String: CatalogClient.Fact]) -> Int? {
            var clients = PushClients()

            clients.take(CatalogClient(facts: facts), of: "a", kind: "mac", on: 1, at: 0)

            return Self.until(clients, rules: rules, at: 0)
        }

        #expect(until(["idle": .secondsAgo(10), "front": .flag(true)]) == 50)
        #expect(until(["idle": .secondsAgo(10), "front": .flag(true), "call": .flag(true)]) == 90)
        #expect(until(["idle": .secondsAgo(10), "front": .flag(false)]) == nil)
        #expect(until(["idle": .secondsAgo(10)]) == nil)
        #expect(until(["idle": .secondsAgo(70), "front": .flag(true)]) == nil)
        // A fact of the other type is another fact.
        #expect(until(["idle": .flag(true), "front": .flag(true)]) == nil)
        #expect(until(["idle": .secondsAgo(1), "front": .secondsAgo(1)]) == nil)
    }

    @Test func silenceAndALostConnectionEndIt() {
        let rules = PushRules.App(active: [["front": .isSo(true)]], silent: 60_000, gone: 20_000)
        var clients = PushClients()

        clients.take(CatalogClient(facts: ["front": .flag(true)]), of: "a", kind: "iphone", on: 1, at: 0)
        #expect(Self.until(clients, rules: rules, at: 10) == 60)
        clients.hangUp(1, at: 10_000)
        #expect(Self.until(clients, rules: rules, at: 10) == 30)
        #expect(Self.until(clients, rules: rules, at: 30) == nil)

        // Hung up long after its last word, the silence is what ends it.
        clients.take(CatalogClient(facts: ["front": .flag(true)]), of: "a", kind: "iphone", on: 2, at: 100_000)
        clients.hangUp(2, at: 150_000)
        #expect(Self.until(clients, rules: rules, at: 150) == 160)
    }

    @Test func whoGoesIsNotThereUntilTheySpeakAgain() {
        for (word, away) in [("quit", PushWord.Away.quit), ("sleep", .sleep), ("lunch", .quit)] {
            var clients = PushClients()

            clients.take(Self.client(away: word), of: "a", kind: "mac", on: 1, at: 0)
            #expect(clients.apps["a"]?.word.away == away)
            #expect(Self.until(clients, at: 0) == nil)
            clients.take(Self.client(), of: "a", kind: "mac", on: 1, at: 1_000)
            #expect(Self.until(clients, at: 1) == 121)
        }
    }

    // MARK: Connections

    @Test func newestConnectionSpeaksForTheApp() {
        var clients = PushClients()

        clients.take(Self.client(idle: 10), of: "a", kind: "mac", on: 1, at: 0)
        clients.take(Self.client(idle: 20), of: "a", kind: "mac", on: 2, at: 0)
        clients.take(Self.client(idle: 30), of: "a", kind: "mac", on: 1, at: 0)
        #expect(Self.until(clients, at: 0) == 100)

        // The older one ends: nothing.
        clients.hangUp(1, at: 1_000)
        #expect(Self.until(clients, at: 1) == 100)
        // The newer one ends, too: what it said stands for a while.
        clients.hangUp(2, at: 2_000)
        #expect(Self.until(clients, at: 2) == 22)
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 3, at: 3_000)
        #expect(Self.until(clients, at: 3) == 123)
    }

    /// An older connection on which it never spoke before is an older one all the same.
    @Test func olderConnectionThatSpeaksLateIsNotHeard() {
        var clients = PushClients()

        clients.take(Self.client(idle: 20), of: "a", kind: "mac", on: 2, at: 0)
        clients.take(Self.client(idle: 30), of: "a", kind: "mac", on: 1, at: 0)
        #expect(clients.apps["a"]?.connections.keys.sorted() == [1, 2])
        #expect(Self.until(clients, at: 0) == 100)
    }

    /// A machine that is listed under two names, whose newer way died unheard at second 100: the
    /// person works on, which is said over the older one. It is heard before what was known of the
    /// last input is over, long before the newer one counts as silent.
    @Test(arguments: [20, 60])
    func olderConnectionSpeaksOnceTheNewerIsDead(step: Int) {
        var clients = PushClients()

        for second in stride(from: 0, through: 100, by: step) {
            for connection in [1, 2] {
                clients.take(Self.client(), of: "a", kind: "mac", on: connection, at: second * 1_000)
            }
        }

        for second in stride(from: 100 / step * step + step, through: 1_000, by: step) {
            // Until it is heard, what was said before has to hold.
            #expect(Self.until(clients, at: second) != nil, "second \(second)")
            clients.take(Self.client(), of: "a", kind: "mac", on: 1, at: second * 1_000)
        }

        #expect(Self.until(clients, at: 1_000) ?? 0 >= 1_000 + 120 - step)

        // The newer one is there after all, and speaks again.
        clients.take(Self.client(idle: 50), of: "a", kind: "mac", on: 2, at: 1_010_000)
        clients.take(Self.client(), of: "a", kind: "mac", on: 1, at: 1_011_000)
        #expect(Self.until(clients, at: 1_011) == 1_080)
    }

    /// The end of the newer one is heard: what was said over the older one since counts at once, and
    /// what was said there before it does not come back.
    @Test func endOfTheNewestLetsTheNextSpeak() {
        var clients = PushClients()

        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 2, at: 0)
        clients.take(Self.client(away: "quit"), of: "a", kind: "mac", on: 1, at: 10_000)
        #expect(Self.until(clients, at: 10) == 120)
        clients.hangUp(2, at: 12_000)
        #expect(Self.until(clients, at: 12) == nil)

        clients = PushClients()
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 1, at: 0)
        clients.take(Self.client(idle: 60), of: "a", kind: "mac", on: 2, at: 5_000)
        clients.hangUp(2, at: 12_000)
        // It goes on, as the older one is there.
        #expect(Self.until(clients, at: 12) == 65)
    }

    /// A Mac on two connections quits, which is said and heard on the newer one, and that one ends.
    /// What arrives on the older one just then was said before, and nobody is there; whoever still
    /// speaks there half a minute later is.
    @Test(arguments: [false, true])
    func lateWordBehindAGoodbyeCountsForNothing(isBeforeTheEnd: Bool) {
        var clients = PushClients()

        clients.take(Self.client(), of: "a", kind: "mac", on: 1, at: 95_000)
        clients.take(Self.client(), of: "a", kind: "mac", on: 2, at: 95_000)
        clients.take(Self.client(away: "quit"), of: "a", kind: "mac", on: 2, at: 105_000)

        if isBeforeTheEnd {
            clients.take(Self.client(idle: 3), of: "a", kind: "mac", on: 1, at: 105_500)
        }

        clients.hangUp(2, at: 106_000)
        #expect(Self.until(clients, at: 106) == nil)
        clients.take(Self.client(idle: 3), of: "a", kind: "mac", on: 1, at: 108_000)
        #expect(Self.until(clients, at: 108) == nil)
        clients.take(Self.client(idle: 3), of: "a", kind: "mac", on: 1, at: 134_999)
        #expect(Self.until(clients, at: 135) == nil)
        clients.take(Self.client(idle: 3), of: "a", kind: "mac", on: 1, at: 135_000)
        #expect(Self.until(clients, at: 135) == 252)
    }

    /// The newer one ends without a goodbye, and the person goes on typing, which is said on the
    /// older one: they are there at once, and no phone rings beside them.
    @Test func wordBehindAnEndWithoutAGoodbyeCounts() {
        var clients = PushClients()

        for connection in [1, 2] {
            clients.take(Self.client(idle: 132), of: "a", kind: "mac", on: connection, at: 166_000)
        }

        clients.hangUp(2, at: 185_000)
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 1, at: 185_000)
        #expect(Self.until(clients, at: 185) == 305)
    }

    /// Of several that said goodbye each keeps the ones before it quiet, whichever was heard last.
    @Test func everyNewerConnectionThatSaidGoodbyeKeepsAnOlderOneQuiet() {
        var clients = PushClients()

        clients.take(Self.client(away: "quit"), of: "a", kind: "mac", on: 3, at: 100_000)
        clients.take(Self.client(idle: 60), of: "a", kind: "mac", on: 1, at: 101_000)
        clients.hangUp(3, at: 102_000)
        clients.hangUp(1, at: 102_000)
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 2, at: 110_000)
        #expect(clients.apps["a"]?.word.said == 100_000)
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 2, at: 130_000)
        #expect(clients.apps["a"]?.word.said == 130_000)
        // A newer one is never kept from it.
        clients.hangUp(2, at: 131_000)
        clients.take(Self.client(idle: 0), of: "a", kind: "mac", on: 4, at: 132_000)
        #expect(clients.apps["a"]?.word.said == 132_000)
    }

    /// Without a word on any of its connections an app is silent, however many are open.
    @Test func silenceIsThatOfAllConnections() {
        var clients = PushClients()
        let rules = PushRules.App(active: [[:]], silent: 60_000, gone: 20_000)

        clients.take(Self.client(), of: "a", kind: "mac", on: 2, at: 0)
        clients.take(Self.client(), of: "a", kind: "mac", on: 1, at: 10_000)
        #expect(Self.until(clients, rules: rules, at: 10) == 70)
        clients.hangUp(1, at: 65_000)
        // The one that was heard last ended a moment ago, and the other one was silent for longer.
        #expect(Self.until(clients, rules: rules, at: 65) == 70)
    }

    @Test func eachAppIsItsOwn() {
        var clients = PushClients()

        clients.take(Self.client(idle: 20), of: "a", kind: "mac", on: 2, at: 0)
        clients.take(Self.client(idle: 30), of: "b", kind: "mac", on: 1, at: 0)
        clients.hangUp(2, at: 0)
        clients.hangUp(7, at: 0)
        #expect(Self.until(clients, "a", at: 0) == 20)
        #expect(Self.until(clients, "b", at: 0) == 90)
    }

    /// Of too many the one heard longest ago goes, and one without a connection first.
    @Test func appsHaveALimit() {
        var clients = PushClients()

        for number in 10..<26 {
            clients.take(Self.client(), of: "\(number)", kind: "mac", on: number, at: number)
        }

        clients.hangUp(20, at: 100)
        #expect(clients.apps.count == 16)
        clients.take(Self.client(), of: "new", kind: "mac", on: 30, at: 200)
        #expect(clients.apps["20"] == nil)
        clients.take(Self.client(), of: "newer", kind: "mac", on: 31, at: 201)
        #expect(clients.apps["10"] == nil)
        #expect(clients.apps.count == 16)
        #expect(clients.apps["newer"] != nil)
    }

    // MARK: What was seen

    @Test func seenIsJudgedByTheLastWord() {
        var clients = PushClients()
        let front = PushRules.App(active: [["front": .isSo(true)]], silent: 60_000, gone: 20_000)

        clients.take(Self.client(idle: 5, away: "quit"), of: "a", kind: "mac", heard: PushHeard(now: 9, input: 7), on: 1, at: 100_000)
        clients.take(CatalogClient(facts: ["front": .flag(true)], visible: ["S"]), of: "i", kind: "iphone", heard: PushHeard(now: 9, input: 7), on: 2, at: 100_000)
        clients.hangUp(2, at: 101_000)

        // That it went, or was lost, takes nothing back. An input shows what the app had heard when it
        // was made, and the screen what it had heard when it said so.
        #expect((6...10).map { clients.apps["a"]?.saw($0, of: "S", by: .input, rules: Self.mac) } == [true, true, false, false, false])
        #expect((6...10).map { clients.apps["i"]?.saw($0, of: "S", by: .visible, rules: front) } == [true, true, true, true, false])
        #expect(clients.apps["i"]?.saw(1, of: "T", by: .visible, rules: front) == false)
        #expect(clients.apps["a"]?.saw(1, of: "S", by: .never, rules: Self.mac) == false)

        // An input with the tab on the screen is both: the mark of the input, and the tab in the word.
        #expect((6...10).map { clients.apps["i"]?.saw($0, of: "S", by: .inputVisible, rules: front) } == [true, true, false, false, false])
        #expect(clients.apps["i"]?.saw(1, of: "T", by: .inputVisible, rules: front) == false)

        // By an app that did not count as active nobody saw anything.
        clients.take(CatalogClient(facts: ["front": .flag(false)], visible: ["S"]), of: "i", kind: "iphone", heard: PushHeard(now: 9), on: 3, at: 100_000)
        #expect(clients.apps["i"]?.saw(1, of: "S", by: .visible, rules: front) == false)
        clients.take(Self.client(idle: 121), of: "a", kind: "mac", heard: PushHeard(input: 9), on: 1, at: 100_000)
        #expect(clients.apps["a"]?.saw(1, of: "S", by: .input, rules: Self.mac) == false)
    }

    /// Nor by one that does not say what it had heard, or by the mark of the other.
    @Test func whoHeardNothingSawNothing() {
        var clients = PushClients()

        clients.take(Self.client(), of: "a", kind: "mac", heard: PushHeard(now: 9), on: 1, at: 0)
        clients.take(CatalogClient(facts: ["idle": .secondsAgo(0)], visible: ["S"]), of: "b", kind: "mac", heard: PushHeard(input: 9), on: 2, at: 0)
        #expect(clients.apps["a"]?.saw(1, of: "S", by: .input, rules: Self.mac) == false)
        #expect(clients.apps["b"]?.saw(1, of: "S", by: .visible, rules: Self.mac) == false)
    }
}
