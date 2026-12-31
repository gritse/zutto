//
//  NotificationRulesTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// The rules in the person's words: what the machines are handed for each, who has heard them, and
/// what a machine wrote down.
struct NotificationRulesTests {
    private static let one = MachineRecord.sample(1)
    private static let two = MachineRecord.sample(2, name: "Attic", host: "attic.example")

    // MARK: Words

    @Test func theUsualOnesAreAsThePlanHasThem() {
        let usual = NotificationRules.usual

        #expect(usual.shared == nil)
        #expect(usual.atMac == NotificationRules.AtMac(idle: 120))
        #expect(usual.settle == 10)
        #expect(usual.needsYou == usual.failed)
        #expect(usual.needsYou.wait == 10)
        #expect(usual.needsYou.atMac == .waits)
        #expect(usual.needsYou.onPhone == .waitsOnScreen)
        #expect(usual.needsYou.seenAtMac == .never)
        #expect(usual.needsYou.seenOnPhone == .onScreen)
        #expect(usual.finished.seenAtMac == .byInput)
        #expect(usual.finished.seenOnPhone == .onScreen)
        #expect(usual.finished.ownAtMac == nil)
        #expect(usual.finished.longest == nil)
    }

    /// Whatever is chosen is handed on and read back as the same, and short enough for an agent.
    @Test func whatIsChosenComesBack() throws {
        for meanwhile in NotificationRules.Meanwhile.allCases {
            for seen in NotificationRules.Seen.allCases {
                for own in [nil, NotificationRules.AtMac(idle: nil), .init(idle: 600), .init(idle: nil, onlyInFront: true), .init(idle: 3_600, onlyInFront: true)] {
                    var rules = NotificationRules.usual

                    rules.settle = 0
                    rules.atMac = NotificationRules.AtMac(idle: 30, onlyInFront: true)
                    rules.failed.atMac = meanwhile
                    rules.failed.onPhone = meanwhile
                    rules.finished.seenAtMac = seen
                    rules.finished.seenOnPhone = seen
                    rules.finished.ownAtMac = own
                    rules.needsYou.longest = 86_400
                    rules.needsYou.wait = 3_600

                    let shared = try #require(rules.shared)

                    #expect(shared.fits)
                    #expect(NotificationRules(shared) == rules)

                    // As the agent reads it, and as this phone does in its next run.
                    let read = try JSONDecoder().decode(CatalogPushRules.self, from: Data(DaemonLine.encoded(shared)))

                    #expect(NotificationRules(read) == rules)
                }
            }
        }
    }

    @Test func eachWordIsTheAgentsOwn() throws {
        var rules = NotificationRules.usual

        rules.atMac.onlyInFront = true
        rules.finished.onPhone = .never
        rules.finished.longest = 1_800
        rules.needsYou.ownAtMac = NotificationRules.AtMac(idle: nil)
        rules.needsYou.seenAtMac = .byInputOnScreen

        let shared = try #require(rules.shared)

        #expect(shared.apps?["mac"] == CatalogPushRules.App(active: [["idle": .within(120), "front": .isSo(true)]], silent: 150, gone: 20))
        #expect(shared.apps?["iphone"] == CatalogPushRules.usual.apps?["iphone"])
        #expect(shared.states?["done"]?.whileActive == ["mac": "hold", "iphone": "drop", "android": "hold_visible"])
        #expect(shared.states?["done"]?.longest == 1_800)
        #expect(shared.states?["blocked"]?.active == ["mac": [[:]]])
        #expect(shared.states?["blocked"]?.seen == ["mac": "input_visible", "iphone": "visible", "android": "visible"])
        #expect(shared.states?["error"] == CatalogPushRules.usual.states?["error"])
    }

    /// Rules of a later app: what is not known here is shown as the usual, and is lost only when
    /// somebody changes something.
    @Test func whatIsNotKnownIsAsUsual() {
        var later = CatalogPushRules.usual

        later.states?["done"]?.whileActive = ["mac": "a later word"]
        later.states?["done"]?.seen = nil
        later.apps = nil
        #expect(NotificationRules(later) == .usual)
        #expect(NotificationRules(CatalogPushRules()) == .usual)

        // There is a way back from them all the same.
        var play = PlayedPush.on(machines: [Self.one])

        play.send(.rules(later))
        #expect(play.notifications.rules == .usual)
        #expect(play.notifications.hasOwnRules)
        play.send(.rules(NotificationRules.usual.shared))
        #expect(!play.notifications.hasOwnRules)
        #expect(play.state.push.rules == nil)
    }

    /// Somebody changed a rule when a question was never seen by the usual ones: that is kept with
    /// it, the page shows it, and the way back leads to the ones of today.
    @Test func rulesThatWereKeptFromBeforeLeadBackToTodays() {
        var before = CatalogPushRules.usual
        var play = PlayedPush.on(machines: [Self.one])

        before.settle = 60
        before.states?["blocked"]?.seen = ["mac": "never", "iphone": "never"]
        play.send(.rules(before))
        play.restart()
        #expect(play.notifications.rules.needsYou.seenOnPhone == .never)
        #expect(play.notifications.rules.settle == 60)
        #expect(play.notifications.hasOwnRules)

        play.send(.rules(NotificationRules.usual.shared))
        #expect(play.notifications.rules.needsYou.seenOnPhone == .onScreen)
        #expect(!play.notifications.hasOwnRules)
    }

    // MARK: Who has heard them

    private static func rules(_ play: PlayedPush) -> [NotifyingMachine.Rules] {
        play.notifications.machines.map(\.rules)
    }

    @Test func eachMachineSaysWhetherItHasThem() {
        var play = PlayedPush.on(machines: [Self.one, Self.two])

        #expect(Self.rules(play) == [.atNextConnection, .atNextConnection])
        play.connect(Self.one.id)
        #expect(Self.rules(play) == [.hears, .atNextConnection])
        play.reply(Self.one.id)
        play.connect(Self.two.id)
        play.reply(Self.two.id)
        play.disconnect(Self.two.id)
        #expect(Self.rules(play) == [.has, .has])

        var rules = NotificationRules.usual

        rules.settle = 60
        play.send(.rules(rules.shared))
        #expect(play.notifications.rules == rules)
        #expect(Self.rules(play) == [.hears, .atNextConnection])
        play.reply(Self.one.id)
        #expect(Self.rules(play) == [.has, .atNextConnection])

        // Known in the next run too, and forgotten with the rules that are back.
        play.restart()
        #expect(play.notifications.rules == rules)
        #expect(Self.rules(play) == [.has, .atNextConnection])
        play.send(.rules(nil))
        #expect(play.notifications.rules == .usual)
        #expect(!play.notifications.hasOwnRules)
        #expect(Self.rules(play) == [.atNextConnection, .has])
    }

    /// An agent from before the rules takes the phone, and skips them.
    @Test func anAgentThatKnowsNoRulesIsTooOld() {
        var play = PlayedPush.on(machines: [Self.one])
        var reply = CatalogReply(id: CatalogOwnID.client)

        play.connect(Self.one.id)
        play.reply(Self.one.id)
        reply.status = SessionExitStatus.usage
        play.send(.catalog(.replied(Self.one.id.catalog, reply)))
        #expect(Self.rules(play) == [.tooOld])
        #expect(play.notifications.machines[0].state == .on)

        // It never has them, also once nobody can ask it, and in the next run.
        play.disconnect(Self.one.id)
        #expect(Self.rules(play) == [.atNextConnection])
        play.restart()
        #expect(Self.rules(play) == [.atNextConnection])

        // Refused before it took the phone, this time.
        play.connect(Self.one.id)
        play.send(.catalog(.replied(Self.one.id.catalog, reply)))
        play.reply(Self.one.id)
        play.disconnect(Self.one.id)
        #expect(Self.rules(play) == [.atNextConnection])
        #expect(play.notifications.machines[0].state == .on)
    }

    /// One that knows of no phones, or wants none, says so on both pages, and whether it is
    /// connected or not.
    @Test(arguments: [(SessionExitStatus.usage, NotifyingMachine.Rules.tooOld), (65, .notOn)])
    func anAgentThatDoesNotTellSaysSo(status: Int32, says: NotifyingMachine.Rules) {
        var play = PlayedPush.on(machines: [Self.one])

        play.connect(Self.one.id)
        play.reply(Self.one.id, status: status, message: "no")
        #expect(Self.rules(play) == [says])
        play.disconnect(Self.one.id)
        #expect(Self.rules(play) == [says])
    }

    // MARK: What a machine wrote down

    private static func log(_ play: PlayedPush) -> NotificationLog? {
        play.notifications.logs[one.id]
    }

    private static func answer(_ lines: [String]?, status: Int32 = 0, message: String? = nil, in play: inout PlayedPush) {
        var reply = CatalogReply.push(id: CatalogOwnID.pushLog, CatalogPushReport(log: lines), revision: 1)

        reply.status = status
        reply.message = message
        play.send(.catalog(.replied(one.id.catalog, reply)))
    }

    @Test func aMachinesLogIsReadAndReadAgain() throws {
        var play = PlayedPush.on(machines: [Self.one])

        play.connect(Self.one.id)
        play.send(.readLog(Self.one.id))
        #expect(Self.log(play) == NotificationLog(state: .loading))

        let request = try #require(play.logsAsked.first?.request)

        #expect(request.ask == "push_log")
        #expect(request.lines == 200)

        // Once, whatever happens meanwhile.
        play.send(.networkChanged(at: play.moment))
        #expect(play.logsAsked.count == 1)

        Self.answer(["one", "two"], in: &play)
        #expect(Self.log(play) == NotificationLog(state: .loaded, lines: ["one", "two"]))

        // What was read stays while it is read again, and when that fails.
        play.send(.readLog(Self.one.id))
        #expect(Self.log(play) == NotificationLog(state: .loading, lines: ["one", "two"]))
        play.disconnect(Self.one.id)
        #expect(Self.log(play) == NotificationLog(state: .failed(.notConnected), lines: ["one", "two"]))

        // An answer nobody waits for changes nothing.
        Self.answer(["three"], in: &play)
        #expect(Self.log(play)?.lines == ["one", "two"])
    }

    @Test func aMachineThatDoesNotHandItOutSaysWhy() {
        var play = PlayedPush.on(machines: [Self.one])

        play.send(.readLog(Self.one.id))
        #expect(Self.log(play)?.state == .failed(.notConnected))
        #expect(play.logsAsked.isEmpty)

        // Asked by itself once it is there, and once.
        play.connect(Self.one.id)
        #expect(Self.log(play)?.state == .loading)
        #expect(play.logsAsked.count == 1)
        Self.answer(nil, status: SessionExitStatus.usage, message: "unknown request", in: &play)
        #expect(Self.log(play)?.state == .failed(.tooOld))

        play.send(.readLog(Self.one.id))
        Self.answer(nil, status: 74, message: "the disk is full", in: &play)
        #expect(Self.log(play)?.state == .failed(.refused(said: "the disk is full")))
    }

    /// One whose connection ends at each question would be asked for ever.
    @Test func aMachineThatNeverAnswersIsAskedOnceMoreAndNoMore() {
        var play = PlayedPush.on(machines: [Self.one])

        play.connect(Self.one.id)
        play.send(.readLog(Self.one.id))
        play.disconnect(Self.one.id)
        play.connect(Self.one.id)
        #expect(Self.log(play)?.state == .loading)
        #expect(play.logsAsked.count == 2)

        for _ in 0 ..< 3 {
            play.disconnect(Self.one.id)
            play.connect(Self.one.id)
            #expect(Self.log(play)?.state == .failed(.noAnswer))
        }

        #expect(play.logsAsked.count == 2)

        // The person can always ask again.
        play.send(.readLog(Self.one.id))
        #expect(play.logsAsked.count == 3)
        Self.answer(["one"], in: &play)
        #expect(Self.log(play) == NotificationLog(state: .loaded, lines: ["one"]))
    }

    /// Nobody waits for it any more; what is on its way is taken all the same.
    @Test func aLogThatWasLeftIsNotAskedForByItself() {
        var play = PlayedPush.on(machines: [Self.one, Self.two])

        play.connect(Self.one.id)
        play.send(.readLog(Self.one.id))
        play.send(.leftLog(Self.one.id))
        play.disconnect(Self.one.id)
        play.connect(Self.one.id)
        #expect(play.logsAsked.count == 1)
        #expect(Self.log(play)?.state == .failed(.notConnected))

        // Before it was there at all.
        play.send(.readLog(Self.two.id))
        play.send(.leftLog(Self.two.id))
        play.connect(Self.two.id)
        #expect(play.logsAsked.count == 1)

        play.send(.readLog(Self.one.id))
        #expect(play.logsAsked.count == 2)
        play.send(.leftLog(Self.one.id))
        Self.answer(["one"], in: &play)
        #expect(Self.log(play) == NotificationLog(state: .loaded, lines: ["one"]))
    }
}
