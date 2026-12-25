//
//  ConnectionHoldTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoSSH

/// A machine that is held back, as its connection knows it: the state decides until
/// when and tells the connection, which holds everyone who asks to it, and says when
/// the moment has come with the app in front.
///
/// A hold that does not hold has a try made that the played machine never answers,
/// and whoever asked would wait for it for good: so each test has a limit.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ConnectionHoldTests {
    private let bench = ConnectionBench()

    private static let heldBack = SessionLaunchError.hostNotReached(reason: "heldBack")

    /// Tells the connection, as the state does, that its machine is held back for
    /// that long from now, or no more.
    private func hold(for time: Duration?) {
        bench.connections.execute(.holdBack(connection: 1, until: time.map { bench.timing.now + $0 }))
    }

    /// What the connection reported, without its word that the hold is over.
    private var made: [ConnectionReport] {
        bench.reports.filter { $0 != .pauseOver }
    }

    // MARK: Whoever asks

    /// Whoever asks for the connection through `MachineConnection` while its machine
    /// is held back is told so at once, and no network is touched, however often it
    /// asks. It is told so as no trouble of the machine's (`StandBy`).
    @Test func whoeverAsksWhileTheMachineIsHeldBackIsToldSoAtOnce() async throws {
        let agent = bench.asker()

        hold(for: .seconds(60))

        for asker in [agent, bench.asker()] {
            #expect(await asker.whenOpen() == Self.heldBack)
        }

        bench.leave()
        bench.connections.execute(.there)
        await bench.until { bench.timing.waiting == 1 }
        bench.timing.elapse(.seconds(59))

        #expect(await agent.whenOpen() == Self.heldBack)
        #expect(bench.ssh.asked.isEmpty)
        #expect(bench.reports.isEmpty)

        // The moment has come: the machine is asked as any.
        bench.timing.elapse(.seconds(1))
        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 1)
        #expect(made == [.trying, .opened])
    }

    /// The one try the engine begins itself reaches the machine: the state looked at
    /// the hold where it decided that. Whoever asks meanwhile waits for that try, and
    /// is told what it came to.
    @Test func theTryTheEngineBeginsItselfReachesAMachineThatIsHeldBack() async throws {
        let agent = bench.asker()

        hold(for: .seconds(60))
        bench.connections.execute(.askAgain(connection: 1))
        await bench.until { bench.ssh.held == 1 }

        let waiting = Task { await agent.whenOpen() }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)

        bench.ssh.answer(.trouble(.noAnswer))

        #expect(await waiting.value == .hostNotReached(reason: "noAnswer"))

        // The hold is as it was: whoever asks next gets no try.
        #expect(await agent.whenOpen() == Self.heldBack)
        #expect(agent.stoodBy == .heldBack)
        #expect(bench.ssh.asked.count == 1)
    }

    /// The person's own try passes a hold: the state lifts it with their go-ahead,
    /// until the try has begun. Whoever asks then, as who follows the machine's
    /// agent does, makes that try, and once it began the hold holds again.
    @Test func thePersonsTryPassesAHoldThatTheStateLiftsUntilItBegan() async throws {
        let agent = bench.asker()
        let moment = bench.timing.now + .seconds(60)

        hold(for: .seconds(60))

        #expect(await agent.whenOpen() == Self.heldBack)

        bench.onReport = { [bench] report in
            if report == .trying {
                bench.connections.execute(.holdBack(connection: 1, until: moment))
            }
        }

        hold(for: nil)
        bench.connections.execute(.goAhead(connection: 1))
        bench.ssh.willAnswer(.trouble(.noAnswer))

        #expect(await agent.whenOpen() == .hostNotReached(reason: "noAnswer"))
        #expect(agent.stoodBy == nil)
        #expect(bench.ssh.asked.count == 1)

        // That was the try. The next one who asks is held back as before.
        #expect(await bench.asker().whenOpen() == Self.heldBack)
        #expect(bench.ssh.asked.count == 1)
    }

    @Test func aLinkThatIsThereAndAKeptTroubleAreSaidAsTheyAre() async throws {
        let agent = bench.asker()

        bench.ssh.willAnswer(.trouble(.loginRefused))

        #expect(await agent.whenOpen() == .needsThePerson(reason: "loginRefused"))

        hold(for: .seconds(60))

        #expect(await agent.whenOpen() == .needsThePerson(reason: "loginRefused"))

        #expect(agent.stoodBy == nil)
        #expect(bench.ssh.asked.count == 1)

        // The person's go-ahead lets go of the trouble, and lifts the hold for their try.
        bench.ssh.willAnswer(.loggedIn)
        hold(for: nil)
        bench.connections.execute(.goAhead(connection: 1))

        #expect(await bench.asker().whenOpen() == nil)
        #expect(bench.reports.contains(.opened))
        #expect(bench.ssh.asked.count == 2)
    }

    // MARK: When the hold is over

    /// When the moment comes with the app in front, the connection says so, once: the
    /// state then decides whether the machine is asked.
    @Test func whenTheHoldIsOverInFrontTheConnectionSaysSoOnce() async throws {
        hold(for: .seconds(60))
        await bench.elapse(.milliseconds(59_999), afterWaits: 1)

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports.isEmpty)

        bench.timing.elapse(.milliseconds(1))
        await bench.until { bench.reports == [.pauseOver] }

        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports == [.pauseOver])
        #expect(bench.timing.waits == [.seconds(60)])
        #expect(bench.timing.waiting == 0)
    }

    /// One wait for each connection: a hold that is told anew, as the machine did not
    /// take another login, has the one moment waited for that counts now.
    @Test func aHoldThatMovesIsWaitedForAnew() async throws {
        hold(for: .seconds(60))
        await bench.until { bench.timing.waiting == 1 }
        bench.timing.elapse(.seconds(40))
        hold(for: .seconds(60))
        await bench.until { bench.timing.waits == [.seconds(60), .seconds(60)] && bench.timing.waiting == 1 }

        bench.timing.elapse(.seconds(59))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports.isEmpty)

        bench.timing.elapse(.seconds(1))
        await bench.until { bench.reports == [.pauseOver] }

        #expect(bench.timing.waiting == 0)
    }

    /// The wait ends with what makes it pointless: the app is left, the hold is taken
    /// back as the person tried or the machine took a login, the machine's record
    /// changed or went, and the store goes. Nothing is said then.
    @Test(arguments: ["the app is left", "the hold is taken back", "the record changes", "the store goes"])
    func theWaitForTheHoldsEndIsGivenUp(when what: String) async throws {
        hold(for: .seconds(60))
        await bench.until { bench.timing.waiting == 1 }

        switch what {
        case "the app is left":
            bench.leave()

        case "the hold is taken back":
            hold(for: nil)

        case "the record changes":
            bench.renew()

        default:
            bench.connections.stop()
        }

        await bench.until { bench.timing.waiting == 0 }
        bench.timing.elapse(.seconds(60))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.reports.isEmpty)
        #expect(bench.timing.waits == [.seconds(60)])
    }

    /// At a return the state decides anew whether the machine is asked. A hold that
    /// is not over then is waited for again, for what is left of it. One whose moment
    /// is past is said to be over at the return, once: the state looked an instant
    /// before the connection is told, when the moment may still have been to come,
    /// and nothing else would have the machine asked.
    @Test func aReturnWaitsForWhatIsLeftOfTheHold() async throws {
        hold(for: .seconds(60))
        await bench.until { bench.timing.waiting == 1 }
        bench.leave()
        await bench.until { bench.timing.waiting == 0 }
        bench.timing.elapse(.seconds(20))
        bench.connections.execute(.there)
        await bench.until { bench.timing.waits == [.seconds(60), .seconds(40)] && bench.timing.waiting == 1 }

        bench.leave()
        await bench.until { bench.timing.waiting == 0 }
        bench.timing.elapse(.seconds(40))
        bench.connections.execute(.there)

        #expect(bench.reports == [.pauseOver])
        #expect(bench.timing.waiting == 0)

        bench.leave()
        bench.timing.elapse(.seconds(3600))
        bench.connections.execute(.there)

        #expect(bench.reports == [.pauseOver])
        #expect(bench.timing.waits == [.seconds(60), .seconds(40)])

        // Whoever asks now has the machine asked.
        bench.ssh.willAnswer(.loggedIn)

        #expect(await bench.asker().whenOpen() == nil)
    }
}
