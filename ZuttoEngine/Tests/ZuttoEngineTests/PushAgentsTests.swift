//
//  PushAgentsTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoPush

/// What the machines' agents are told about this phone, over connections that are there anyway,
/// and what the screen says of each.
struct PushAgentsTests {
    private static let one = MachineRecord.sample(1)
    private static let two = MachineRecord.sample(2, name: "Attic", host: "attic.example")

    private static let subscribe = "push_subscribe"
    private static let unsubscribe = "push_unsubscribe"
    private static let test = "push_test"

    /// A phone that is told, with its first machine connected and having taken that.
    private static func told(machines: [MachineRecord] = [one]) -> PlayedPush {
        var play = PlayedPush.on(machines: machines)

        play.connect(one.id)
        play.reply(one.id)

        return play
    }

    private static func state(_ play: PlayedPush, _ index: Int = 0) -> NotifyingMachine.State {
        play.notifications.machines[index].state
    }

    // MARK: Telling

    @Test func nothingIsToldWhileNobodyWantsTo() {
        var play = PlayedPush.started(machines: [Self.one])

        play.connect(Self.one.id)
        play.disconnect(Self.one.id)
        play.connect(Self.one.id)

        #expect(play.told.isEmpty)
        #expect(play.state.push.agents.isEmpty)
    }

    @Test func aConnectedMachineIsToldEverythingItNeeds() throws {
        var play = PlayedPush.on()

        #expect(play.told.isEmpty)
        #expect(Self.state(play) == .atNextConnection)

        play.connect(Self.one.id)

        let request = try #require(play.told.last?.request)
        let push = try #require(request.push)
        let machine = play.shared.machines[0]

        #expect(play.words(to: Self.one.id) == [Self.subscribe])
        #expect(request.id == CatalogOwnID.pushSubscribe)
        #expect(push.phone == machine.phone.uuidString)
        #expect(push.address == machine.address.text)
        #expect(push.endpoint == "https://push.zutto.sh/v1/push")
        #expect(push.scheme == "hpke-p384-psk")
        #expect(push.states == ["blocked"])
        #expect(push.rules == .usual)
        #expect(push.key == machine.keys?.recipient.publicKeyBytes.base64URL)
        #expect(Self.state(play) == .turningOn)

        play.reply(Self.one.id)
        #expect(Self.state(play) == .on)

        // Whatever happens then, it is told once on one connection.
        play.send(.networkChanged(at: play.moment))
        #expect(play.told.count == 1)
    }

    @Test func eachConnectionIsToldAnew() {
        var play = Self.told()

        play.disconnect(Self.one.id)
        #expect(Self.state(play) == .on, "it tells also while it is not connected")

        play.connect(Self.one.id)
        #expect(play.words(to: Self.one.id) == [Self.subscribe, Self.subscribe])
        #expect(Self.state(play) == .on)
    }

    /// The connection went before the answer: the next one begins anew.
    @Test func whatWasNotAnsweredIsToldOnTheNextConnection() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.disconnect(Self.one.id)
        #expect(Self.state(play) == .atNextConnection)

        play.connect(Self.one.id)
        #expect(play.told.count == 2)
    }

    @Test func whatChangesMeanwhileIsToldBehindTheAnswer() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.send(.tell(of: ["blocked", "error"]))
        play.send(.tell(of: ["blocked", "error", "done"]))
        #expect(play.told.count == 1)

        play.reply(Self.one.id)
        #expect(play.told.count == 2)
        #expect(play.told.last?.request.push?.states == ["blocked", "error", "done"])

        play.reply(Self.one.id)
        #expect(play.told.count == 2)
    }

    /// Rules somebody changed are kept, and told whole. A machine that is connected hears them at
    /// once. Another goes by the older ones until it is, and tells this phone all the same.
    @Test func otherRulesAreTold() throws {
        var rules = CatalogPushRules.usual

        rules.settle = 60

        var play = Self.told(machines: [Self.one, Self.two])

        play.connect(Self.two.id)
        play.reply(Self.two.id)
        play.disconnect(Self.two.id)
        play.told = []
        play.change { $0.push.rules = rules }

        #expect(play.told.map(\.machine) == [Self.one.id])
        #expect(play.told.last?.request.push?.rules == rules)
        #expect(play.file.found?.rules == rules)
        #expect(Self.state(play) == .on)
        #expect(Self.state(play, 1) == .on)

        play.restart()
        #expect(play.state.push.usedRules == rules)
        #expect(Self.state(play, 1) == .on)
        play.connect(Self.two.id)
        #expect(play.told.last?.request.push?.rules == rules)

        // The usual ones are in no file: a later app may have others.
        play.change { $0.push.rules = nil }
        #expect(play.file.found?.rules == nil)
        #expect(play.state.push.usedRules == .usual)
    }

    /// How the last message went is still said of a machine that has not heard the new rules.
    @Test func otherRulesHideNoProblemOfAMachineThatIsAway() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.reply(Self.one.id, last: "unreachable")
        play.disconnect(Self.one.id)
        play.change { $0.push.rules = CatalogPushRules(settle: 0) }
        #expect(Self.state(play) == .serverNotReached)

        // Other states it does not tell of yet.
        play.send(.tell(of: ["blocked", "done"]))
        #expect(Self.state(play) == .atNextConnection)
    }

    /// The server had another secret, and the machine has to know the other address.
    @Test func anotherAddressIsTold() {
        var play = Self.told()

        play.send(.token("cd02"))
        play.answer(.addressTaken)

        #expect(play.told.count == 2)
        #expect(play.told.last?.request.push?.address == play.shared.machines[0].address.text)
    }

    /// A reply taken for another's leaves its own request waiting, and has a good connection given
    /// up: no two askers have one id, and the looks after a sleep, which count down, begin below
    /// all others.
    @Test func theIdsAreNobodyElses() {
        let ids = [CatalogOwnID.pushSubscribe, CatalogOwnID.pushUnsubscribe, CatalogOwnID.pushTest]
        let others = [CatalogOwnID.client, CatalogOwnID.ping, CatalogOwnID.settings]

        #expect(Set(ids + others).count == 6)
        #expect((ids + others).allSatisfy { $0 > CatalogOwnID.firstCheck && $0 < 1 })
        #expect(ids.allSatisfy(CatalogOwnID.isAboutPush))
        #expect(!(others + [CatalogOwnID.firstCheck, 1]).contains(where: CatalogOwnID.isAboutPush))
    }

    /// Each goes by its answer, so a connection that gives none is given up for it.
    @Test func eachRequestIsWaitedFor() {
        #expect(CatalogRequest.pushSubscribe(id: 1, CatalogPush(phone: "p")).isWaitedFor)
        #expect(CatalogRequest.pushUnsubscribe(id: 1, phone: "p").isWaitedFor)
        #expect(CatalogRequest.pushTest(id: 1, phone: "p").isWaitedFor)
    }

    // MARK: Telling no more

    @Test func turnedOffAConnectedMachineIsToldSo() {
        var play = Self.told(machines: [Self.one, Self.two])
        let phone = play.shared.machines[0].phone.uuidString

        play.send(.turn(on: false))

        #expect(play.words(to: Self.one.id) == [Self.subscribe, Self.unsubscribe])
        #expect(play.told.last?.request.push == CatalogPush(phone: phone))
        #expect(play.words(to: Self.two.id).isEmpty)

        play.reply(Self.one.id)
        #expect(play.state.push.agents.isEmpty)

        play.disconnect(Self.one.id)
        play.connect(Self.one.id)
        #expect(play.told.count == 2)
    }

    @Test func turnedOffAndOnAgainItIsToldTheNewAddress() {
        var play = Self.told()

        play.send(.turn(on: false))
        play.send(.turn(on: true))
        play.reply(Self.one.id)

        #expect(play.words(to: Self.one.id) == [Self.subscribe, Self.unsubscribe, Self.subscribe])
        #expect(play.told.last?.request.push?.phone == play.shared.machines[0].phone.uuidString)
    }

    /// The server tells its agent, which works without a connection too.
    @Test func aRemovedMachineIsToldNothing() {
        var play = Self.told()

        play.send(.machines(.remove(Self.one.id)))

        #expect(play.told.count == 1)
        #expect(play.state.push.agents.isEmpty)
    }

    // MARK: Answers

    @Test(arguments: [
        (nil, NotifyingMachine.State.on),
        ("sent", .on),
        ("unknown_address", .on),
        ("unreachable", .serverNotReached),
        ("no_certificates", .noCertificates),
        ("refused", .lastNotSent),
        ("removed", .lastNotSent),
        ("a later word", .lastNotSent),
    ] as [(String?, NotifyingMachine.State)])
    func howTheLastMessageWentIsSaid(last: String?, state: NotifyingMachine.State) {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.reply(Self.one.id, last: last)

        #expect(Self.state(play) == state)
    }

    /// An agent from before there were messages. It costs one line at each connection.
    @Test func anOlderAgentIsTooOld() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.reply(Self.one.id, status: 64, message: "unknown request")
        #expect(Self.state(play) == .tooOld)
        #expect(!play.notifications.machines[0].canTest)

        play.send(.networkChanged(at: play.moment))
        #expect(play.told.count == 1)

        // Updated by now.
        play.disconnect(Self.one.id)
        #expect(Self.state(play) == .tooOld)
        play.connect(Self.one.id)
        play.reply(Self.one.id)
        #expect(Self.state(play) == .on)
    }

    @Test func aRefusalSaysTheMachinesWords() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.reply(Self.one.id, status: 65, message: "16 phones are told\u{7} already\n")

        guard case .notOn(let said?) = Self.state(play) else {
            Issue.record("it stands otherwise: \(Self.state(play))")

            return
        }

        #expect(said.hasPrefix("16 phones are told"))
        #expect(!said.contains { $0.isNewline || $0 == "\u{7}" })
    }

    /// The server lost its database: told once more, it knows the address again.
    @Test func anAddressTheServerDoesNotKnowIsTold() {
        var play = PlayedPush.on()

        play.connect(Self.one.id)
        play.reply(Self.one.id, last: "unknown_address", at: 7)
        #expect(play.requests.count == 2)

        play.answer(.stored(refreshAfter: 86_400))
        play.disconnect(Self.one.id)
        play.connect(Self.one.id)
        play.reply(Self.one.id, last: "unknown_address", at: 7)
        #expect(play.requests.count == 2)
    }

    /// An answer nobody waits for changes nothing, and none of these reaches what follows the
    /// machine's list.
    @Test func answersNobodyWaitsForChangeNothing() {
        var play = Self.told()
        let before = play.state

        for id in [CatalogOwnID.pushSubscribe, CatalogOwnID.pushUnsubscribe, CatalogOwnID.pushTest] {
            play.send(.catalog(.replied(Self.one.id.catalog, .refused(id: id, "no"))))
        }

        #expect(play.state == before)
        #expect(play.told.count == 1)
    }

    /// Between two runs it is known which machines tell this phone.
    @Test func aMachineThatTellsIsKnownAfterTheNextStart() {
        var play = Self.told(machines: [Self.one, Self.two])

        play.restart()

        #expect(Self.state(play, 0) == .on)
        #expect(Self.state(play, 1) == .atNextConnection)

        // Of what it does not tell yet it has to hear.
        play.send(.tell(of: ["blocked", "done"]))
        #expect(Self.state(play, 0) == .atNextConnection)
    }

    /// The same in the run in which it was told: what it took is not what the person wants now.
    @Test func whatAMachineThatIsNotConnectedDoesNotTellYetIsSaid() {
        var play = Self.told()

        // Connected, it is about to hear.
        play.send(.tell(of: ["blocked", "done"]))
        #expect(Self.state(play) == .on)

        play.disconnect(Self.one.id)
        #expect(Self.state(play) == .atNextConnection)

        play.send(.tell(of: ["blocked"]))
        #expect(Self.state(play) == .on)
    }

    /// Its agent has forgotten this phone by then.
    @Test func aMachineThatWasNotToldForSixtyDaysDoesNotTell() {
        var play = Self.told()

        play.disconnect(Self.one.id)
        play.now += PushState.toldLimit - 1
        play.restart()
        #expect(Self.state(play) == .on)

        play.now += 1
        play.comeBack()
        #expect(Self.state(play) == .atNextConnection)
    }

    @Test func aMachineTooManyDoesNotTell() {
        let machines = (1...65).map { MachineRecord.sample($0, name: "Machine \($0)", host: "\($0).example") }
        var play = PlayedPush.on(machines: machines)

        play.connect(machines[64].id)

        #expect(play.told.isEmpty)
        #expect(Self.state(play, 64) == .notOn(said: nil))
    }

    // MARK: The message to see that one arrives

    @Test func aMessageIsAskedForSentAndArrives() {
        var play = Self.told()

        #expect(play.notifications.machines[0].canTest)
        play.send(.test(Self.one.id))
        #expect(play.words(to: Self.one.id) == [Self.subscribe, Self.test])
        #expect(play.told.last?.request.push == CatalogPush(phone: play.shared.machines[0].phone.uuidString))
        #expect(play.notifications.machines[0].test == .sending)

        // A second one on one connection would be refused.
        play.send(.test(Self.one.id))
        #expect(play.told.count == 2)

        _ = play.look()
        play.reply(Self.one.id, last: "sent")
        #expect(play.look() == [.waitForTest(Self.one.id, number: 1, .seconds(30))])
        #expect(play.notifications.machines[0].test == .sent)

        play.send(.testArrived(Self.one.id))
        #expect(play.notifications.machines[0].test == .arrived)

        play.send(.testOver(Self.one.id, number: 1))
        #expect(play.notifications.machines[0].test == .arrived)
        #expect(play.notifications.machines[0].canTest)
    }

    /// Apple can be faster than the agent's answer.
    @Test func oneThatArrivesBeforeTheAnswerHasArrived() {
        var play = Self.told()

        play.send(.test(Self.one.id))
        play.send(.testArrived(Self.one.id))
        play.reply(Self.one.id, last: "sent")

        #expect(play.notifications.machines[0].test == .arrived)
    }

    @Test func oneThatDoesNotComeIsLate() {
        var play = Self.told()

        play.send(.test(Self.one.id))
        play.reply(Self.one.id, last: "sent")
        play.send(.testOver(Self.one.id, number: 1))
        #expect(play.notifications.machines[0].test == .late)

        // The time of an earlier one says nothing of the next.
        play.send(.test(Self.one.id))
        play.reply(Self.one.id, last: "sent")
        play.send(.testOver(Self.one.id, number: 1))
        #expect(play.notifications.machines[0].test == .sent)

        play.send(.testArrived(Self.one.id))
        #expect(play.notifications.machines[0].test == .arrived)
    }

    @Test func oneThatWasNotSentSaysWhy() {
        var play = Self.told()

        play.send(.test(Self.one.id))
        play.reply(Self.one.id, last: "unreachable")
        #expect(play.notifications.machines[0].test == .notSent(said: nil))

        play.send(.test(Self.one.id))
        play.reply(Self.one.id, status: 65, message: "this phone is not told")
        #expect(play.notifications.machines[0].test == .notSent(said: "this phone is not told"))
    }

    /// Nobody sees any more whether it comes, so nothing is said of it when the app is back.
    @Test func leavingTheAppForgetsAMessageThatIsOnItsWay() {
        var play = Self.told()

        play.send(.test(Self.one.id))
        play.reply(Self.one.id, last: "sent")
        play.leave()
        play.send(.testOver(Self.one.id, number: 1))
        play.comeBack()

        #expect(play.notifications.machines[0].test == nil)
    }

    @Test func aConnectionThatGoesTakesAnUnansweredOneAlong() {
        var play = Self.told()

        play.send(.test(Self.one.id))
        play.disconnect(Self.one.id)
        #expect(play.notifications.machines[0].test == nil)
        #expect(!play.notifications.machines[0].canTest)
    }

    // MARK: What the screen says first

    @Test func theFirstThingThatIsWrongIsSaid() {
        var play = PlayedPush.on()

        #expect(play.notifications.problem == nil)

        play.failsToWriteFile = true
        play.send(.tell(of: ["blocked", "done"]))
        #expect(play.notifications.problem == .notKept)

        play.send(.token("cd02"))
        play.answer(.mistake("invalid"))
        #expect(play.notifications.problem == .appTooOld)

        play.restart()
        play.send(.token("ef03"))
        play.answer(.noAnswer)
        #expect(play.notifications.problem == .serverSilent)

        play.send(.offline(true))
        #expect(play.notifications.problem == .offline)

        play.permission = .denied
        play.comeBack()
        #expect(play.notifications.problem == .denied)
        #expect(play.notifications.isOn)
    }

    /// Nothing can arrive then, so no machine is said to be on, and none can be tried. They are
    /// there again once the person allowed it.
    @Test func whileTheyAreDeniedNoMachineIsShown() {
        var play = Self.told(machines: [Self.one, Self.two])

        #expect(play.notifications.machines.count == 2)

        play.permission = .denied
        play.comeBack()
        #expect(play.notifications.machines.isEmpty)
        #expect(play.notifications.isOn)

        play.permission = .allowed
        play.comeBack()
        #expect(play.notifications.machines.map(\.state) == [.on, .atNextConnection])
    }

    /// Without a token no message can come, whatever the machines say.
    @Test func thatAppleGivesNoTokenIsSaidUntilItDoes() throws {
        var play = PlayedPush.started(machines: [Self.one])

        play.token = nil
        play.send(.turn(on: true))
        #expect(play.notifications.problem == .appleSilent)
        #expect(play.requests.isEmpty)

        // It is asked again by itself, after a while that grows.
        #expect(play.tokenWait?.time == .seconds(30))
        play.endTokenWait()
        #expect(play.tokenWait?.time == .seconds(120))
        #expect(play.notifications.problem == .appleSilent)

        play.token = "ab01"
        play.endTokenWait()
        #expect(play.notifications.problem == nil)
        #expect(play.requests.count == 1)
    }

    /// Something keeps the phone from Apple, and it says nothing at all.
    @Test func thatAppleSaysNothingIsSaidOnceItHadTime() {
        var play = PlayedPush.started(machines: [Self.one])

        play.saysNothing = true
        play.send(.turn(on: true))
        #expect(play.notifications.problem == nil)

        play.endTokenWait()
        #expect(play.notifications.problem == .appleSilent)
        #expect(play.look().filter { $0 == .askForToken }.count == 2)

        // It has the time it had at first once the app is back, and nobody waits while it is away.
        play.leave()
        play.endTokenWait()
        #expect(play.look().isEmpty)
        play.comeBack()
        #expect(play.tokenWait?.time == .seconds(30))

        play.send(.token("ab01"))
        #expect(play.notifications.problem == nil)
        play.endTokenWait()
        #expect(play.notifications.problem == nil)

        // With a token a refusal keeps nothing from coming.
        play.send(.token(nil))
        #expect(play.notifications.problem == nil)
    }

    @Test func turnedOffNothingIsSaidOfApple() {
        var play = PlayedPush.started(machines: [Self.one])

        play.token = nil
        play.send(.turn(on: true))
        play.send(.turn(on: false))
        play.endTokenWait()

        #expect(play.notifications.problem == nil)
        #expect(!play.state.push.isAppleSilent)
    }

    @Test func aServerThatAnswersAgainIsSaidNoMore() {
        var play = PlayedPush.on()

        play.send(.token("cd02"))
        play.answer(.unavailable(after: nil))
        #expect(play.notifications.problem == .serverSilent)

        play.endWait()
        play.answer(.stored(refreshAfter: 86_400))
        #expect(play.notifications.problem == nil)
    }

    @Test func offThatWasNotKeptIsSaid() {
        var play = PlayedPush.on()

        play.send(.offline(true))
        play.failsToWriteFile = true
        play.send(.turn(on: false))

        #expect(!play.notifications.isOn)
        #expect(play.notifications.problem == .notKept)
        #expect(play.notifications.machines.isEmpty)
    }

    @Test func theDemoCannotBeTurnedOn() {
        let state = MobileState()
        let notifications = Notifications(state, tellers: [:], isDemo: true)

        #expect(notifications.problem == .demo)
        #expect(!notifications.canChange)
    }

    // MARK: The number on the icon

    @Test func theIconIsToldWhatTheListsSay() throws {
        var play = PlayedPush.on(machines: [Self.one, Self.two])
        let phones = play.shared.machines.map(\.phone)

        #expect(play.numbers.last == PushNumbers(known: [:], phones: phones))

        play.send(.counted([Self.one.id: 2]))
        #expect(play.numbers.last == PushNumbers(known: [phones[0]: 2], phones: phones))

        let count = play.numbers.count

        play.send(.networkChanged(at: play.moment))
        #expect(play.numbers.count == count)

        // Leaving says it once more, and so does coming back, when messages may have come.
        play.leave()
        #expect(play.numbers.count == count + 1)
        play.comeBack()
        #expect(play.numbers.count == count + 2)

        play.send(.machines(.remove(Self.two.id)))
        #expect(play.numbers.last == PushNumbers(known: [phones[0]: 2], phones: [phones[0]]))

        play.send(.turn(on: false))
        #expect(play.numbers.last == PushNumbers())

        // Also then once more, as a message that was under way may have said another.
        let off = play.numbers.count

        play.leave()
        play.comeBack()
        #expect(play.numbers[off...].allSatisfy { $0 == PushNumbers() } && play.numbers.count == off + 2)
    }
}
