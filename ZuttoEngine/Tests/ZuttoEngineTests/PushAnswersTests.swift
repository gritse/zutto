//
//  PushAnswersTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoPush

/// What each answer of the push server comes to.
struct PushAnswersTests {
    private static let one = MachineRecord.sample(1)

    /// A phone whose first registration is under way.
    private static func asking(machines: [MachineRecord] = [one]) -> PlayedPush {
        var play = PlayedPush.started(machines: machines)

        play.send(.turn(on: true))
        _ = play.look()

        return play
    }

    private static func waits(_ effects: [PushEffect]) -> [Duration] {
        effects.compactMap { effect in
            if case .wait(_, let time) = effect {
                return time
            }

            return nil
        }
    }

    // MARK: To a registration

    @Test func whatWasStoredIsRememberedWithItsTime() throws {
        var play = Self.asking()
        let mark = try #require(play.sent).registration.mark

        play.answer(.stored(refreshAfter: 7_200))

        #expect(play.file.found?.registered == PushFile.Registered(at: play.now, body: mark, refreshAfter: 7_200))
        #expect(play.state.push.server.request == nil)
    }

    /// What changed while a request was under way is told behind it, one at a time.
    @Test func whatChangesMeanwhileIsToldAfterTheAnswer() throws {
        var play = Self.asking()

        play.send(.token("cd02"))
        #expect(play.requests.count == 1)

        play.answer(.stored(refreshAfter: 86_400))
        #expect(play.requests.count == 2)
        #expect(try #require(play.sent).registration.target == "cd02")
    }

    @Test func anotherSecretMakesAnotherRegistrationWithOtherAddressesAndTheSameKeys() throws {
        var play = Self.asking()
        let old = play.shared
        let told = play.state.subscription(of: Self.one.id)

        play.answer(.wrongSecret)

        let sent = try #require(play.sent)

        #expect(play.requests.count == 2)
        #expect(sent.device != old.device)
        #expect(play.shared.machines[0].address != old.machines[0].address)
        #expect(play.shared.machines[0].phone == old.machines[0].phone)
        #expect(play.shared.machines[0].key == old.machines[0].key)
        #expect(play.shared.machines[0].secret == old.machines[0].secret)
        #expect(play.shared.machines[0].name == "Workshop")

        // It is none of this phone's, so there is nothing to end.
        #expect(play.shared.leaving.isEmpty)

        // The machine's agent has to be told the other address.
        #expect(play.state.subscription(of: Self.one.id) != told)
    }

    @Test func aSecondOneInARowEndsItForThisRun() {
        var play = Self.asking()

        play.answer(.wrongSecret)
        play.answer(.wrongSecret)
        play.comeBack()
        play.send(.networkChanged(at: play.moment))

        #expect(play.requests.count == 2)
        #expect(play.state.push.server.stop == .refused)

        play.restart()
        #expect(play.requests.count == 3)
    }

    @Test func aGoodAnswerBetweenTheTwoStartsTheCountAnew() {
        var play = Self.asking()

        play.answer(.wrongSecret)
        play.answer(.stored(refreshAfter: 86_400))
        play.send(.token("cd02"))
        play.answer(.wrongSecret)

        #expect(play.state.push.server.stop == nil)
        #expect(play.requests.count == 4)
    }

    @Test func aTakenAddressMakesOtherOnesForEveryMachine() throws {
        var play = Self.asking(machines: [Self.one, .sample(2, name: "Attic", host: "attic.example")])
        let old = play.shared

        play.answer(.addressTaken)

        #expect(try #require(play.sent).device == old.device)
        #expect(zip(play.shared.machines, old.machines).allSatisfy { $0.address != $1.address && $0.key == $1.key && $0.phone == $1.phone })
        #expect(play.requests.count == 2)
        #expect(play.keys == .found(play.shared))
    }

    /// The second time in a row it is another registration, and the old one is ended.
    @Test func aSecondTakenAddressIsAsAnotherSecret() throws {
        var play = Self.asking()
        let old = try #require(play.shared.device)

        play.answer(.addressTaken)
        play.answer(.addressTaken)

        let new = try #require(play.sent).device

        #expect(new != old)
        #expect(play.shared.leaving == [old])

        play.answer(.addressTaken)
        #expect(play.state.push.server.stop == .refused)
        #expect(play.shared.device == new)
        #expect(play.shared.leaving == [old])
        #expect(play.requests.last == .end(old))
    }

    @Test func aMistakeIsNotRepeatedBeforeTheNextStart() {
        var play = Self.asking()

        play.answer(.mistake("invalid"))
        play.comeBack()
        play.send(.networkChanged(at: play.moment))
        play.send(.token("cd02"))

        #expect(play.requests.count == 1)
        #expect(play.state.push.server.stop == .appIsTooOld)

        play.restart()
        #expect(play.requests.count == 2)
    }

    /// The server's own time lasts, whatever happens on the phone.
    @Test func tooManyWaitsAsLongAsTheServerSays() {
        var play = Self.asking()

        play.answer(.tooMany(after: 90))
        #expect(Self.waits(play.look()) == [.seconds(90)])

        play.leave()
        play.comeBack()
        play.send(.networkChanged(at: play.moment))
        play.send(.token("cd02"))
        #expect(play.requests.count == 1)

        play.endWait()
        #expect(play.requests.count == 2)
    }

    @Test(arguments: [PushServerAnswer.noAnswer, .unavailable(after: nil)])
    func withoutAGoodAnswerItWaitsLongerEachTime(answer: PushServerAnswer) {
        var play = Self.asking()

        for _ in 0..<6 {
            play.answer(answer)
            play.endWait()
        }

        #expect(Self.waits(play.look()) == [.seconds(5), .seconds(30), .seconds(120), .seconds(600), .seconds(600), .seconds(600)])
        #expect(play.requests.count == 7)

        play.answer(.stored(refreshAfter: 86_400))
        play.send(.token("cd02"))
        play.answer(answer)
        #expect(Self.waits(play.look()) == [.seconds(5)])
    }

    @Test func aServerThatSaysWhenIsLeftAloneThatLong() {
        var play = Self.asking()

        play.answer(.unavailable(after: 40))
        play.endWait()
        play.answer(.unavailable(after: 1))

        #expect(Self.waits(play.look()) == [.seconds(40), .seconds(30)])
    }

    @Test func aReturnOrAnotherNetworkEndsTheWait() {
        var play = Self.asking()

        play.answer(.noAnswer)
        play.send(.networkChanged(at: play.moment))
        #expect(play.requests.count == 2)

        play.answer(.noAnswer)
        play.leave()
        play.comeBack()
        #expect(play.requests.count == 3)

        // The wait that was given up is over later, and is no other's.
        play.answer(.noAnswer)
        play.send(.waited(1))
        #expect(play.requests.count == 3)
    }

    @Test func whileTheAppIsAwayNoWaitLeadsToARequest() {
        var play = Self.asking()

        play.answer(.noAnswer)
        play.leave()
        play.endWait()
        #expect(play.requests.count == 1)

        play.comeBack()
        #expect(play.requests.count == 2)
    }

    /// One that was owed though nothing changed, as the daily one, is not forgotten when it
    /// fails.
    @Test func aRefreshThatFailedIsMadeAgain() {
        var play = PlayedPush.on()

        play.now += 86_400_000
        play.comeBack()
        play.answer(.noAnswer)
        play.endWait()

        #expect(play.requests.count == 3)

        play.answer(.stored(refreshAfter: 86_400))
        play.comeBack()
        #expect(play.requests.count == 3)
    }

    // MARK: What a machine's agent says

    @Test func anAddressTheServerDidNotKnowIsToldOnce() {
        var play = PlayedPush.on()

        play.send(.unknownAddress(Self.one.id, at: 7, now: play.moment))
        #expect(play.look().prefix(1) == [.askForToken])
        #expect(play.requests.count == 2)
        play.answer(.stored(refreshAfter: 86_400))

        // The same word again, as each connection says it.
        play.moment += .seconds(3_600)
        play.send(.unknownAddress(Self.one.id, at: 7, now: play.moment))
        #expect(play.requests.count == 2)

        play.send(.unknownAddress(Self.one.id, at: 8, now: play.moment))
        #expect(play.requests.count == 3)
        play.answer(.stored(refreshAfter: 86_400))

        // Not more than one in ten minutes, and then the word still counts.
        play.moment += .seconds(599)
        play.send(.unknownAddress(Self.one.id, at: 9, now: play.moment))
        #expect(play.requests.count == 3)

        play.moment += .seconds(1)
        play.send(.unknownAddress(Self.one.id, at: 9, now: play.moment))
        #expect(play.requests.count == 4)
    }

    // MARK: To the end of a registration

    @Test(arguments: [PushServerAnswer.ended, .wrongSecret])
    func aRegistrationThatIsGoneIsForgotten(answer: PushServerAnswer) {
        var play = PlayedPush.on()

        play.send(.turn(on: false))
        play.answer(answer)

        #expect(play.shared == PushShared())
        #expect(play.requests.count == 2)
    }

    @Test func theEndIsTriedAgainAfterTheSameWaits() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))
        _ = play.look()
        play.answer(.noAnswer)
        play.endWait()
        play.answer(.tooMany(after: 90))
        play.endWait()

        #expect(Self.waits(play.look()) == [.seconds(5), .seconds(90)])
        #expect(play.requests(since: 1) == [.end(device), .end(device), .end(device)])
    }

    @Test func anEndTheServerDoesNotTakeIsLeftForTheNextRun() throws {
        var play = PlayedPush.on()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))
        play.answer(.mistake("invalid"))
        play.comeBack()

        #expect(play.requests.count == 2)
        #expect(play.shared.leaving == [device])

        play.restart()
        #expect(play.requests(since: 2) == [.end(device)])
    }

    /// The end is told only behind the answer to the registration before it. If there was
    /// none, that may still be on its way, and is ended once more a minute later.
    @Test func aRegistrationWithoutAnAnswerIsEndedTwice() throws {
        var play = Self.asking()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))
        #expect(play.requests.count == 1)

        play.answer(.noAnswer)
        play.endWait()
        #expect(play.requests(since: 1) == [.end(device)])

        _ = play.look()
        play.answer(.ended)
        #expect(play.look() == [.waitToEndAgain(device.id, .seconds(60))])
        #expect(play.shared.leaving == [device])

        play.send(.endAgain(device.id))
        #expect(play.requests(since: 1) == [.end(device), .end(device)])

        play.answer(.ended)
        #expect(play.shared.leaving.isEmpty)
        #expect(play.requests.count == 3)
    }

    @Test func aRegistrationThatWasAnsweredAfterItWasTurnedOffIsEndedOnce() throws {
        var play = Self.asking()
        let device = try #require(play.shared.device)

        play.send(.turn(on: false))
        play.answer(.stored(refreshAfter: 86_400))
        play.answer(.ended)

        #expect(play.requests(since: 1) == [.end(device)])
        #expect(play.shared == PushShared())
        #expect(play.file == .found(PushFile()))
    }
}
