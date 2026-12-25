//
//  ConnectionAskingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// Asking for a machine's connection (`MachineConnection.whenOpen`), on a played
/// machine: one try for all who ask, a link that is there shared by them, and when
/// nothing is made at all.
@MainActor
struct ConnectionAskingTests {
    private let bench = ConnectionBench()

    /// Asked of `MachineConnection`: everyone who asks `whenOpen` waits for one try.
    @Test func everyoneWhoAsksWaitsForOneTry() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let other = bench.asker()

        async let first = agent.whenOpen()
        async let second = tab.whenOpen()

        await bench.until { bench.ssh.held == 1 }

        // One who asks while the try is under way waits for it too.
        async let third = other.whenOpen()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.reports == [.trying])

        bench.ssh.answer(.loggedIn)

        #expect(await first == nil)
        #expect(await second == nil)
        #expect(await third == nil)
        #expect(bench.ssh.asked.count == 1)
        #expect(bench.ssh.links.count == 1)
        #expect(bench.reports == [.trying, .opened])

        // And whoever asks afterwards is handed the link that is there.
        #expect(await bench.asker().whenOpen() == nil)
        #expect(bench.ssh.asked.count == 1)
        #expect(bench.reports == [.trying, .opened])
    }

    @Test func everyoneWhoWaitedIsToldWhyTheTryFailed() async throws {
        let agent = bench.asker()
        let tab = bench.asker()

        async let first = agent.whenOpen()
        async let second = tab.whenOpen()

        await bench.until { bench.ssh.held == 1 }
        bench.ssh.answer(.trouble(.noAnswer))

        #expect(await first == .hostNotReached(reason: "noAnswer"))
        #expect(await second == .hostNotReached(reason: "noAnswer"))
        #expect(bench.ssh.asked.count == 1)
        #expect(bench.reports == [.trying, .failed(.noAnswer)])

        // Nothing is tried again by itself: the next who asks has a try made.
        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 2)
    }

    @Test func theLinkIsMadeWithTheKeptHostKeyAndThisPhonesKey() async throws {
        await bench.open(bench.asker())

        #expect(bench.ssh.asked == [SSHServer(host: "workshop.example", port: 22, user: "me", hostKey: .golden)])

        guard case .ready(let signer) = bench.key else {
            return
        }

        #expect(bench.ssh.keys == [signer.publicKey])
    }

    /// What only the person can mend is kept where the connection is made: whoever
    /// asks is told so at once, and no network is touched for the machine.
    @Test(arguments: [
        SSHTrouble.notSSH,
        .nothingInCommon,
        .unknownHostKey(.golden),
        .otherHostKey(shown: .fresh(), kept: .golden),
        .loginRefused,
        .keyCannotSign,
    ])
    func aTroubleOnlyThePersonCanMendIsKeptAndTouchesNoNetwork(trouble: SSHTrouble) async throws {
        let agent = bench.asker()
        let word = try #require(Trouble(of: trouble)).kind.rawValue

        bench.ssh.willAnswer(.trouble(trouble))

        #expect(await agent.whenOpen() == .needsThePerson(reason: word))
        #expect(bench.reports == [.trying, .failed(trouble)])

        // Whoever asks, and however often: the machine is not asked again.
        for asker in [agent, bench.asker(), bench.asker()] {
            #expect(await asker.whenOpen() == .needsThePerson(reason: word))
        }

        bench.connections.execute(.open(connection: 1))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.reports == [.trying, .failed(trouble)])

        // Neither a return to the app nor a change of the network lets it go.
        bench.connections.execute(.away)
        bench.connections.execute(.closeLinks)
        bench.connections.execute(.there)
        bench.connections.execute(.prove(connection: 1))

        #expect(await agent.whenOpen() == .needsThePerson(reason: word))
        #expect(bench.ssh.asked.count == 1)

        // The person's go-ahead does.
        bench.connections.execute(.goAhead(connection: 1))
        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 2)
    }

    /// What the machine or the network may mend by itself is not kept.
    @Test(arguments: [SSHTrouble.offline, .localNetworkDenied, .unknownName, .noAnswer, .refused, .tooSlow, .ended(.machineClosed)])
    func aTroubleThatMayPassIsNotKept(trouble: SSHTrouble) async throws {
        let agent = bench.asker()
        let word = try #require(Trouble(of: trouble)).kind.rawValue

        bench.ssh.willAnswer(.trouble(trouble), .loggedIn)

        #expect(await agent.whenOpen() == .hostNotReached(reason: word))
        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 2)
    }

    @Test func aChangedRecordLetsGoOfWhatWasKeptWithItsConnection() async throws {
        let old = bench.asker()

        bench.ssh.willAnswer(.trouble(.loginRefused))

        #expect(await old.whenOpen() == .needsThePerson(reason: "loginRefused"))

        bench.renew()

        // The connection that is over makes nothing any more, whoever still has its way.
        #expect(await old.whenOpen() == .hostNotReached(reason: "connectionOver"))
        #expect(bench.ssh.asked.count == 1)

        bench.ssh.willAnswer(.loggedIn)

        #expect(await bench.asker().whenOpen() == nil)
        #expect(bench.ssh.asked.count == 2)
    }

    @Test func withoutAKeyNothingIsAskedOfTheMachine() async throws {
        let agent = bench.asker()

        bench.key = .awaited

        #expect(await agent.whenOpen() == .hostNotReached(reason: "phoneKeyAwaited"))

        bench.key = .unusable

        #expect(await agent.whenOpen() == .needsThePerson(reason: "phoneKeyUnusable"))
        #expect(bench.ssh.asked.isEmpty)
        #expect(bench.reports == [.noKey, .noKey])
    }

    /// Whoever waited for a try is told what there is now, not what that try came
    /// to. Two machines are listed at one place: this one's try is under way without
    /// a host key, the person trusts the key through the other, this try fails for
    /// want of the key, and the store answers that in the same pass with its
    /// go-ahead and a new try. Whoever waited for the old try waits for the new one,
    /// and is not told that the machine waits for the person.
    @Test func whoWaitedForATryThePersonSawToMeanwhileWaitsForTheNextOne() async throws {
        let agent = bench.asker()
        let tab = bench.asker()

        bench.onReport = { [bench] report in
            if report == .failed(.unknownHostKey(.golden)) {
                bench.connections.execute(.goAhead(connection: 1))
                bench.connections.execute(.open(connection: 1))
            }
        }

        async let first = agent.whenOpen()
        async let second = tab.whenOpen()

        await bench.until { bench.ssh.held == 1 }
        bench.ssh.answer(.trouble(.unknownHostKey(.golden)))
        await bench.until { bench.ssh.asked.count == 2 && bench.ssh.held == 1 }

        #expect(bench.reports == [.trying, .failed(.unknownHostKey(.golden)), .trying])

        bench.ssh.answer(.loggedIn)

        #expect(await first == nil)
        #expect(await second == nil)
        #expect(bench.ssh.links.count == 1)
        #expect(bench.reports == [.trying, .failed(.unknownHostKey(.golden)), .trying, .opened])
    }

    /// The same when the new try fails too: whoever waited is told what that one
    /// came to.
    @Test func whoWaitedIsToldWhatTheLastTryCameTo() async throws {
        let agent = bench.asker()
        var answered = false

        bench.onReport = { [bench] report in
            if report == .failed(.unknownHostKey(.golden)), !answered {
                answered = true
                bench.connections.execute(.goAhead(connection: 1))
                bench.connections.execute(.open(connection: 1))
            }
        }

        async let answer = agent.whenOpen()

        await bench.until { bench.ssh.held == 1 }
        bench.ssh.answer(.trouble(.unknownHostKey(.golden)))
        await bench.until { bench.ssh.asked.count == 2 && bench.ssh.held == 1 }
        bench.ssh.answer(.trouble(.otherHostKey(shown: .golden, kept: .golden)))

        #expect(await answer == .needsThePerson(reason: "hostKeyChanged"))
        #expect(bench.ssh.asked.count == 2)
    }

    /// Whoever waited for a try that made its link after the app was left is told
    /// what there is now: that the app is away. The link is closed again, and never
    /// handed out.
    @Test func whoWaitedForATryThatEndedAfterTheAppWasLeftIsToldThatItIsAway() async throws {
        let agent = bench.asker()

        async let answer = agent.whenOpen()

        await bench.until { bench.ssh.held == 1 }

        // The machine takes the login in the moment the app is left.
        bench.ssh.answer(.loggedIn)
        bench.leave()

        #expect(await answer == .hostNotReached(reason: "away"))
        await bench.until { bench.ssh.links.count == 1 && bench.ssh.open == 0 }

        #expect(bench.reports == [.trying, .unused])
    }

    /// The same when the link is gone between the try's end and the moment whoever
    /// waited goes on: nobody is told that a link is there which is not.
    @Test func whoWaitedIsNotToldOfALinkThatWasTakenOutMeanwhile() async throws {
        let agent = bench.asker()

        // The app is left in the very pass in which the link is made.
        bench.onReport = { [bench] report in
            if report == .opened {
                bench.leave()
            }
        }

        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == .hostNotReached(reason: "away"))

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "away")) {
            try await agent.run(line: "connect")
        }

        await bench.until { bench.ssh.open == 0 }
    }

    @Test func whoWaitedIsNotToldOfALinkWhoseConnectionIsOver() async throws {
        let agent = bench.asker()

        bench.onReport = { [bench] report in
            if report == .opened {
                bench.connections.execute(.end(connection: 1))
            }
        }

        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == .hostNotReached(reason: "connectionOver"))
        #expect(bench.ssh.open == 0)
    }

    /// One who asked and went away, its task cancelled, takes nothing from the
    /// others who wait for the same try.
    @Test func oneWhoWentAwayTakesNothingFromTheOthersWhoWait() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let first = Task { await agent.whenOpen() }
        let second = Task { await tab.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        first.cancel()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.held == 1)
        #expect(bench.ssh.asked.count == 1)

        bench.ssh.answer(.loggedIn)

        #expect(await second.value == nil)
        #expect(await first.value == nil)
        #expect(bench.ssh.links.count == 1 && bench.ssh.open == 1)
    }

    /// A machine that a return to the app has asked again keeps what it waits for
    /// until it answers: whoever asks meanwhile waits for that try, a try that comes
    /// to nothing lets nothing go, and a login that is taken does.
    @Test func aMachineAskedAgainKeepsItsTroubleUntilItAnswers() async throws {
        let agent = bench.asker()

        bench.ssh.willAnswer(.trouble(.loginRefused))

        #expect(await agent.whenOpen() == .needsThePerson(reason: "loginRefused"))

        // Asked again, and the app is left before the machine answers: the try goes
        // on for the time the leaving has, and is cut then.
        bench.connections.execute(.askAgain(connection: 1))
        await bench.until { bench.ssh.held == 1 }

        async let waiting = agent.whenOpen()

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 2)

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        #expect(bench.ssh.held == 1)

        bench.timing.elapse(.seconds(2))

        #expect(await waiting == .hostNotReached(reason: "away"))
        #expect(bench.reports == [.trying, .failed(.loginRefused), .trying, .cut])
        await bench.until { bench.ssh.held == 0 }

        // Back, the trouble is kept as before: nobody's asking touches the network.
        bench.connections.execute(.there)

        #expect(await agent.whenOpen() == .needsThePerson(reason: "loginRefused"))
        #expect(bench.ssh.asked.count == 2)

        // Asked again and taken, it is let go of.
        bench.ssh.willAnswer(.loggedIn)
        bench.connections.execute(.askAgain(connection: 1))

        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 3)

        // With a link there, or a try under way, asking again does nothing.
        bench.connections.execute(.askAgain(connection: 1))

        #expect(bench.ssh.asked.count == 3)
    }

    /// What tests ask after every action of a store: whether the state and the
    /// connections say the same. Here they are made to differ.
    @Test func aStateThatSaysOtherwiseThanTheConnectionsIsToldApart() async throws {
        var state = ConnectionsState()
        let listed = [MachineRecord.sample()]

        func disagreements(with machines: [MachineRecord] = listed, isThere: Bool = true) -> Int {
            bench.connections.disagreements(with: state, machines: machines, isThere: isThere).count
        }

        state.records[ConnectionBench.machine] = ConnectionRecord(number: 1)

        #expect(disagreements() == 0)
        #expect(disagreements(isThere: false) == 1)

        // A machine that is reached elsewhere, as another user, or is not listed any more.
        #expect(disagreements(with: [.sample(host: "cellar.example")]) == 1)
        #expect(disagreements(with: [.sample(port: 2222)]) == 1)
        #expect(disagreements(with: [.sample(user: "root")]) == 1)
        #expect(disagreements(with: []) == 1)

        await bench.open(bench.asker())

        #expect(disagreements() == 1)

        state.records[ConnectionBench.machine]?.phase = .open

        #expect(disagreements() == 0)

        state.records[ConnectionBench.machine]?.phase = .doubted
        state.records[ConnectionBench.machine]?.waitsFor = .loginRefused
        state.records[ConnectionBench.machine]?.notRun = .channelRefused

        #expect(disagreements() == 3)

        state = ConnectionsState()

        #expect(disagreements() == 1)
    }

    /// Each who asks has a way of its own, which is never shared.
    @Test func eachWhoAsksIsHandedAWayOfItsOwn() {
        #expect(bench.asker() !== bench.asker())
    }

    /// Reports name the connection and the moment, so that the state can tell a
    /// report of a connection that is no more.
    @Test func eachReportNamesItsConnectionAndTheMoment() async throws {
        bench.timing.elapse(.seconds(7))
        bench.ssh.willAnswer(.trouble(.loginRefused))

        _ = await bench.asker().whenOpen()

        #expect(bench.actions == [
            .reported(ConnectionBench.machine, connection: 1, .trying, at: bench.timing.now),
            .reported(ConnectionBench.machine, connection: 1, .failed(.loginRefused), at: bench.timing.now),
        ])
    }
}
