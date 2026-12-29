//
//  TabSessionTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine

/// What an attach's session takes for settled of what was typed into it, on a time
/// the test moves: what the session printed nothing after is in doubt; a print that
/// comes a while after it says that it arrived; one that comes sooner may have been
/// on its way, and says so only once a link that stopped carrying would have been
/// found out.
@MainActor
struct TabSessionTests {
    private final class Clock {
        var now = ContinuousClock.now
    }

    private let clock = Clock()
    private let client = FakeTabClient()
    private let session: TabSession

    /// The message `send("deploy")` sends.
    private let deploy = UUID()

    init() {
        session = TabSession(attach: 1, client: client, times: TabTimes(), proof: .seconds(3), now: { [clock] in clock.now })
        session.takesInput = true
    }

    private func type(_ text: String) {
        session.write(Array(text.utf8)[...])
    }

    /// A message as a screen sends it: pasted, and Return behind it.
    ///
    /// - Parameter time: How long the handing over takes before the paste is written.
    private func send(_ text: String, taking time: Duration = .zero) {
        session.sending(deploy) {
            clock.now += time
            session.write(Array(text.utf8)[...])
            session.write([13])
        }
    }

    @Test func nothingTypedIsNothingInDoubt() {
        session.giveBack(10)

        #expect(session.unconfirmed == nil)
        #expect(session.unsettled == nil)
    }

    @Test func whatNothingWasPrintedAfterIsInDoubtHoweverLongAgo() {
        type("yes\n")
        clock.now += .seconds(3600)

        #expect(session.unconfirmed == .keys)
        #expect(session.unsettled == .keys)
    }

    /// A spinner's next frame, which was on its way when the key was pressed.
    @Test func aPrintRightAfterSettlesNothingYet() {
        type("yes\n")
        clock.now += .milliseconds(100)
        session.giveBack(1)

        // The session printed after it, which is all that counts where the session
        // spoke last; a connection that went says nothing of it.
        #expect(session.unconfirmed == nil)
        #expect(session.unsettled == .keys)

        // More prints that come as soon change nothing.
        clock.now += .seconds(2)
        session.giveBack(1)

        #expect(session.unsettled == .keys)
    }

    @Test func aPrintAWhileAfterSettlesIt() {
        #expect(TabTimes().answer == .seconds(3))

        type("yes\n")
        clock.now += .milliseconds(100)
        session.giveBack(1)
        clock.now += .milliseconds(2900)
        session.giveBack(1)

        #expect(session.unconfirmed == nil)
        #expect(session.unsettled == nil)
    }

    /// A shell that printed its prompt at once and nothing since: what was typed is
    /// settled once a link that stopped carrying would have been found out. That is
    /// made of the follower's quiet and wait, the proof's time as the connections
    /// were given it, and the time a print may take, and follows each of them.
    @Test func aPrintRightAfterSettlesItOnceADeadLinkWouldHaveBeenFoundOut() {
        #expect(CatalogHandler.Times.remoteMachine.silenceUntilGivenUp == .seconds(15))
        #expect(TabTimes().foundOut(proof: .seconds(3)) == .seconds(21))
        #expect(TabTimes().foundOut(proof: .seconds(10)) == .seconds(28))

        var times = TabTimes()

        times.answer = .seconds(5)
        #expect(times.foundOut(proof: .seconds(3)) == .seconds(23))

        type("ls\n")
        clock.now += .milliseconds(50)
        session.giveBack(100)
        clock.now += .milliseconds(20900)

        #expect(session.unsettled == .keys)

        clock.now += .milliseconds(50)

        #expect(session.unsettled == nil)
    }

    /// Every key counts the time anew: what is typed on and on is settled by no
    /// echo of a key before.
    @Test func typingOnKeepsItUnsettled() {
        for _ in 0..<10 {
            type("x")
            clock.now += .seconds(1)
            session.giveBack(1)
        }

        #expect(session.unsettled == .keys)

        clock.now += .seconds(2)
        session.giveBack(1)

        #expect(session.unsettled == nil)
    }

    /// A message's own bytes and its Return are the message, and no keys with a
    /// moment of their own: a print that settles the message, by the moment it was
    /// handed over, leaves no keys in doubt that were written a moment after that.
    @Test func aMessageIsNoKey() {
        send("deploy", taking: .milliseconds(1))

        #expect(client.written == "deploy\r")
        #expect(session.unconfirmed == .messages([deploy]))

        clock.now += .milliseconds(2999)
        session.giveBack(1)

        #expect(session.unconfirmed == nil)
        #expect(session.unsettled == nil)
    }

    @Test func aMessageThatIsNotSettledIsWhatIsToldWithTheKeysAfterIt() {
        send("deploy")
        clock.now += .seconds(1)
        session.giveBack(1)
        type("y")

        // The session printed after the message and not after the key.
        #expect(session.unconfirmed == .keys)
        #expect(session.unsettled == .messages([deploy]))

        // Once the message is settled, keys alone are.
        clock.now += .seconds(3)
        session.giveBack(1)
        type("n")

        #expect(session.unsettled == .keys)
    }

    /// A message that was answered, and then keys for a minute, arrows or letters
    /// with less than three seconds between them, each echoed at once: the message
    /// is settled by its own moment, and the keys are what is in doubt. It does
    /// not go back into the box, to be sent a second time.
    @Test(arguments: ["answered a while after it", "answered at once"])
    func keysTypedOnAndOnDoNotKeepAnOldMessageInDoubt(how: String) {
        send("deploy")

        if how == "answered a while after it" {
            clock.now += .seconds(4)
            session.giveBack(1)

            #expect(session.unsettled == nil)
        } else {
            clock.now += .milliseconds(100)
            session.giveBack(1)

            #expect(session.unsettled == .messages([deploy]))
        }

        for _ in 0..<30 {
            clock.now += .seconds(2)
            type("x")
            clock.now += .milliseconds(50)
            session.giveBack(1)
        }

        #expect(session.unsettled == .keys)
        #expect(session.unconfirmed == nil)
    }

    /// The other way: a message the session printed nothing after stays what is
    /// told, however long keys are typed behind it, while nothing comes back.
    @Test func keysTypedOnAndOnBehindAMessageNothingAnsweredLeaveTheMessageInDoubt() {
        send("deploy")

        for _ in 0..<30 {
            clock.now += .seconds(2)
            type("x")
        }

        #expect(session.unsettled == .messages([deploy]))
        #expect(session.unconfirmed == .messages([deploy]))
    }

    /// And a message that only a print right after it followed is in doubt until a
    /// dead link would have been found out, by its own moment: keys typed
    /// meanwhile neither shorten nor lengthen that.
    @Test func aMessageIsSettledByItsOwnMomentWhateverIsTypedAfterIt() {
        send("deploy")
        clock.now += .milliseconds(100)
        session.giveBack(1)

        for _ in 0..<10 {
            clock.now += .seconds(2)
            type("x")
        }

        #expect(session.unsettled == .messages([deploy]))

        clock.now += .seconds(1)

        #expect(session.unsettled == .keys)
    }

    @Test func whatWasToldIsInDoubtNoMore() {
        type("yes\n")
        #expect(session.end(bySessionsWord: false) == .keys)

        #expect(session.unconfirmed == nil)
        #expect(session.unsettled == nil)
    }

    /// Each message has a moment of its own, and is told or settled by itself.
    @Test func everyMessageThatNothingAnsweredIsInDoubtAndTheOthersArrived() {
        let ids = [UUID(), UUID(), UUID()]
        var settled: [Message.ID] = []

        session.onSettled = { settled += $0 }

        func send(_ id: Message.ID) {
            session.sending(id) { type("m") }
        }

        send(ids[0])
        clock.now += TabTimes().answer
        session.giveBack(1)

        #expect(settled == [ids[0]])

        send(ids[1])
        clock.now += .milliseconds(100)
        session.giveBack(1)
        send(ids[2])

        #expect(session.unsettled == .messages([ids[1], ids[2]]))
        #expect(session.unconfirmed == .messages([ids[2]]))

        // The session spoke last: what it printed after arrived.
        #expect(session.end(bySessionsWord: true) == .messages([ids[2]]))
        #expect(settled == [ids[0], ids[1]])
        #expect(session.unsettled == nil)
    }

    /// A message of several parts is one, and its last part counts.
    @Test func thePartsOfAMessageAreOne() {
        let id = UUID()

        session.sending(id) { type("/a.png") }
        clock.now += TabTimes().answer
        session.sending(id) { type(" look") }
        session.giveBack(1)

        #expect(session.unsettled == .messages([id]))
    }

    /// Refused, nothing was typed.
    @Test func whatIsRefusedIsNotInDoubt() {
        session.takesInput = false
        type("yes\n")

        #expect(session.unsettled == nil)
        #expect(client.written.isEmpty)
    }

    /// A question lies over the terminal. What a program asked is answered all the same, and a message that is on its
    /// way is not cut in two.
    @Test func aKeyBehindAQuestionIsDroppedWithoutAWord() {
        var refused = 0
        var isAsking = true

        session.onRefused = { refused += 1 }
        session.isBehindSomething = { isAsking }

        type("yes\n")
        #expect(client.written.isEmpty)
        #expect(session.unsettled == nil)
        #expect(refused == 0)

        session.answer(Array("I".utf8)[...])
        send("deploy")
        #expect(client.written == "Ideploy\r")

        isAsking = false
        type("no")
        #expect(client.written == "Ideploy\rno")
    }

    /// Which ends are the session's word: only after the others does a print that
    /// came too soon count for nothing.
    @Test func whichLossesAreTheSessionsWord() {
        let spoken: [SessionLoss] = [.sessionEnded, .replaced, .unreachable, .protocolError, .olderVersion, .otherVersion, .couldNotStart(.hostNotReached(reason: ""))]
        let silent: [SessionLoss] = [.connectionLost, .noAnswer, .couldNotReach(.hostNotReached(reason: ""))]

        #expect(spoken.filter(\.isTheSessionsWord) == spoken)
        #expect(silent.filter(\.isTheSessionsWord) == [])
    }
}
