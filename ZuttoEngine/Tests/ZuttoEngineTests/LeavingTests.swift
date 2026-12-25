//
//  LeavingTests.swift
//  ZuttoEngineTests
//

import CryptoKit
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// Leaving the app and coming back, where the connections are made: on played links
/// and on time the test moves. While the app is away whoever asks is told so at once
/// and nothing is made; every link is closed once what was sent on it has left, and a
/// try that was under way is waited for, all of it within two seconds; the owner says
/// that the links are closed only once they ended; and the return comes before
/// anything connects.
@MainActor
struct LeavingTests {
    private let bench = ConnectionBench()

    @Test func whileTheAppIsAwayWhoeverAsksIsToldSoAtOnceAndNothingIsMade() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        bench.leave()
        await bench.until { link.isClosed }

        for asker in [agent, bench.asker()] {
            #expect(await asker.whenOpen() == .hostNotReached(reason: "away"))

            await #expect(throws: SessionLaunchError.hostNotReached(reason: "away")) {
                try await asker.run(line: "connect")
            }

            asker.doubt()
        }

        bench.connections.execute(.askAgain(connection: 1))
        bench.connections.execute(.prove(connection: 1))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.reports == [.trying, .opened])

        // A wait that was given up is gone a few turns of the main actor later, which other tests share.
        #expect(await eventually { bench.timing.waiting == 0 })
    }

    /// Before the app was in front the first time, nothing is made either, though
    /// this phone has its key and the machine would take it.
    @Test func beforeTheAppWasInFrontNothingIsMade() async throws {
        let signer = SSHSigner(p256: P256.Signing.PrivateKey())

        let connections = PhoneConnections(services: PhoneConnection.Services(
            ssh: bench.ssh,
            limits: SSHLimits(),
            times: ConnectionTimes(),
            timing: bench.timing,
            key: { .ready(signer) },
            hostKey: { _ in SSHHostKey.golden.line }
        ))

        connections.execute(.keep(ConnectionRequest(machine: ConnectionBench.machine, connection: 1, host: "workshop.example", port: 22, user: "me")))
        connections.execute(.askAgain(connection: 1))

        let asker = try #require(connections.asker(for: ConnectionBench.machine))

        #expect(await asker.whenOpen() == .hostNotReached(reason: "away"))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.isEmpty)

        // In front, the same asking makes the try.
        connections.execute(.there)
        bench.ssh.willAnswer(.loggedIn)

        #expect(await asker.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 1)
    }

    /// A link nothing rides is closed at once, without the time moving.
    @Test func aLinkNothingRidesIsClosedAtOnce() async throws {
        let link = await bench.open(bench.asker())
        let moment = bench.timing.now

        bench.leave()
        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(!link.isGivenUp)
        #expect(bench.timing.now == moment)

        // No report says so: the app's state knows that it left.
        #expect(bench.reports == [.trying, .opened])
    }

    /// The owner says that the links are closed once they ended, not when they were
    /// told to: until then the close may not have left the phone.
    @Test func theLinksAreSaidClosedOnceTheyEnded() async throws {
        let link = await bench.open(bench.asker())

        link.holdItsEnd()
        bench.leave()
        await bench.until { link.isClosed }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.closings == 0)

        link.end()
        await bench.until { bench.closings == 1 }
    }

    /// And a link whose end does not come is waited for no longer than the two
    /// seconds, and is given up then: a close that has not left the phone by then
    /// does not leave it later.
    @Test func aLinkWhoseEndDoesNotComeIsWaitedForTwoSecondsAtMost() async throws {
        let link = await bench.open(bench.asker())

        link.holdItsEnd()
        bench.leave()
        await bench.until { link.isClosed && bench.timing.waits.contains(.seconds(2)) }

        bench.timing.elapse(.milliseconds(1900))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.closings == 0)
        #expect(!link.isGivenUp)

        bench.timing.elapse(.milliseconds(100))
        await bench.until { bench.closings == 1 }

        #expect(link.isGivenUp)
    }

    /// The links close once everything was sent.
    @Test func aLinkIsClosedOnceWhatWasSentOnItHasLeft() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)
        let moment = bench.timing.now

        played.holdWhatIsSent()
        program.transport.send(Array("close\n".utf8))

        bench.leave()
        await bench.until { played.draining == 1 }

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.closings == 0)

        played.drain()
        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(!link.isGivenUp)
        #expect(played.sent == Array("close\n".utf8))

        // The time did not move: nothing waited for the limit. And nobody asked a program that is still
        // open how it ended: of that one, no more is known than that its words left the phone.
        #expect(bench.timing.now == moment)
        #expect(played.asked.isEmpty)
    }

    /// A program that was closed a moment before the app is left, or let go of, still
    /// rides: its last words are waited for, as a tab's `close` to its session.
    @Test(arguments: ["closed", "closed a turn before", "let go of", "let go of a turn before"])
    func aProgramClosedAMomentBeforeLeavingHasItsLastWordsWaitedFor(how: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        var program: (any MachineProgram)? = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        played.holdWhatIsSent()
        program?.transport.send(Array("close\n".utf8))

        if how.hasPrefix("closed") {
            program?.transport.close()
        } else {
            program = nil
        }

        // With a turn of the main actor between the close and the leaving, or none.
        if how.hasSuffix("before") {
            try await Task.sleep(for: .milliseconds(20))
        }

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.closings == 0)
        #expect(played.draining >= 1)

        played.drain()
        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(played.sent == Array("close\n".utf8))

        _ = program
    }

    /// That a program's last words left the phone does not say that they arrived: a
    /// machine ends a program with its link, whatever that had not read yet. So a
    /// program that was closed here, or let go of, is waited for until the machine
    /// said how it ended, or did not in the time a closed program has. Behind the
    /// machine's word the link is closed in order; without it, it is given up, as
    /// nothing says that the program will not read its last words later.
    @Test(arguments: ["the machine says how it ended", "the machine does not say so in time", "let go of"])
    func aProgramClosedHereIsWaitedForUntilTheMachineSaidHowItEnded(how: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        var program: (any MachineProgram)? = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)
        let moment = bench.timing.now

        played.holdItsEnd()
        program?.transport.send(Array("close\n".utf8))

        if how == "let go of" {
            program = nil
        } else {
            program?.transport.close()
        }

        bench.leave()
        await bench.until { played.waitingForItsEnd == 1 }

        try await Task.sleep(for: .milliseconds(20))

        // Everything has left the phone, and the link is still there.
        #expect(played.isClosed)
        #expect(played.draining == 0)
        #expect(!link.isClosed)
        #expect(bench.closings == 0)
        #expect(played.asked == [SSHLimits().closing])

        if how == "the machine does not say so in time" {
            played.runOutOfTime()
        } else {
            played.end(.exited(0))
        }

        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(link.isGivenUp == (how == "the machine does not say so in time"))
        #expect(played.sent == Array("close\n".utf8))
        #expect(bench.timing.now == moment)

        _ = program
    }

    /// Two seconds at most, for a machine that does not say how a program ended too:
    /// its link is given up then.
    @Test func aProgramThatDoesNotSayHowItEndedIsWaitedForTwoSecondsAtMost() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        played.holdItsEnd()
        program.transport.close()

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) && played.waitingForItsEnd == 1 }

        bench.timing.elapse(.milliseconds(1900))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.closings == 0)

        bench.timing.elapse(.milliseconds(100))
        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(link.isGivenUp)
    }

    /// Two seconds at most: what has not left the phone by then never does.
    @Test func aLinkIsClosedAfterTwoSecondsWhateverStillWaitsToLeave() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")

        try #require(link.programs.first).holdWhatIsSent()
        program.transport.send(Array("close\n".utf8))

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        bench.timing.elapse(.milliseconds(1900))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.closings == 0)

        bench.timing.elapse(.milliseconds(100))
        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(link.isGivenUp)
        #expect(ConnectionTimes().leaving == .seconds(2))

        // What rode it is no cut: it was closed here.
        #expect(await program.ending(within: .seconds(2)).how == .unknown)
    }

    /// If the system says earlier that the app's time ends: at once, a link and a try
    /// alike. The link is given up, with what it had not sent.
    @Test func whenTheSystemSaysThatTheTimeEndsEverythingIsEndedAtOnce() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")

        try #require(link.programs.first).holdWhatIsSent()
        program.transport.send([1])

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        #expect(!link.isClosed)

        bench.connections.execute(.closeLinksNow)

        // With no time left: the reset was made when this returned, as the app's
        // time is given back right behind it.
        #expect(link.isClosed)
        #expect(link.isGivenUp)
        #expect(link.isGivenUpAtOnce)
        #expect(bench.closings == 1)
    }

    /// A link that is being proven when the app is left is in doubt, and nothing
    /// proves it now: it is given up, unless the machine's word of a program that
    /// was closed here says meanwhile that it answers.
    @Test(arguments: ["nothing was closed", "the machine says how a closed program ended"])
    func aLinkThatWasBeingProvenWhenTheAppWasLeftIsGivenUpUnlessTheMachineAnswers(how: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        agent.doubt()
        await bench.until { link.proving == 1 }

        if how != "nothing was closed" {
            played.holdItsEnd()
            program.transport.close()
        }

        bench.leave()

        if how != "nothing was closed" {
            await bench.until { played.waitingForItsEnd == 1 }
            played.end(.exited(0))
        }

        await bench.until { bench.closings == 1 }

        #expect(link.isClosed)
        #expect(link.isGivenUp == (how == "nothing was closed"))

        _ = program
    }

    @Test func whenTheSystemSaysThatTheTimeEndsATryIsCutAtOnce() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()

        #expect(bench.closings == 0)

        bench.connections.execute(.closeLinksNow)

        #expect(bench.closings == 1)
        #expect(bench.reports == [.trying, .cut])
        #expect(await waiting.value == .hostNotReached(reason: "away"))
        await bench.until { bench.ssh.held == 0 }
    }

    // MARK: A try that is under way

    /// A try that is under way when the app is left goes on for the time the leaving
    /// has. The machine takes the login within it: the link is closed again and never
    /// handed out, and only then are the links said closed.
    @Test func aTryTheMachineTakesAfterTheAppWasLeftHasItsLinkClosedAndIsWaitedFor() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()

        try await Task.sleep(for: .milliseconds(20))

        // Not given up, and not said done.
        #expect(bench.ssh.held == 1)
        #expect(bench.closings == 0)

        bench.ssh.holdTheEndOfLinks()
        bench.ssh.answer(.loggedIn)
        await bench.until { bench.ssh.links.count == 1 && bench.link.isClosed }

        let link = bench.link

        try await Task.sleep(for: .milliseconds(20))

        // The link is closed, and its end is waited for too.
        #expect(bench.closings == 0)
        #expect(bench.reports == [.trying, .unused])

        link.end()
        await bench.until { bench.closings == 1 }

        #expect(await waiting.value == .hostNotReached(reason: "away"))
        #expect(bench.ssh.asked.count == 1)
    }

    /// The machine refuses the login within that time: that is known, kept and
    /// reported, where a try that was cut would be offered again at the next return.
    @Test func aTryTheMachineRefusesAfterTheAppWasLeftIsKeptAndReported() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()
        bench.ssh.answer(.trouble(.loginRefused))
        await bench.until { bench.closings == 1 }

        #expect(bench.reports == [.trying, .failed(.loginRefused)])
        #expect(await waiting.value == .needsThePerson(reason: "loginRefused"))

        // Back, it is kept: nobody's asking touches the network.
        bench.connections.execute(.there)

        #expect(await agent.whenOpen() == .needsThePerson(reason: "loginRefused"))
        #expect(bench.ssh.asked.count == 1)
    }

    /// The machine does not answer within the two seconds: the try is cut then.
    /// Nothing is known of the machine by that, and nothing is kept for it: back,
    /// whoever asks has a try made.
    @Test func aTryThatDoesNotAnswerInTheTimeTheLeavingHasIsCut() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        bench.timing.elapse(.milliseconds(1900))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.held == 1)
        #expect(bench.closings == 0)

        bench.timing.elapse(.milliseconds(100))
        await bench.until { bench.closings == 1 }

        #expect(bench.reports == [.trying, .cut])
        #expect(await waiting.value == .hostNotReached(reason: "away"))
        await bench.until { bench.ssh.held == 0 }

        bench.connections.execute(.there)
        bench.ssh.willAnswer(.loggedIn)

        #expect(await agent.whenOpen() == nil)
        #expect(bench.ssh.asked.count == 2)
    }

    /// A machine that takes the login of a try that was cut, a moment too late, has
    /// the link closed again all the same.
    @Test func aLinkOfATryThatWasCutIsClosedAgain() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }

        // The machine's answer and the end of the time fall together.
        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }
        bench.ssh.answer(.loggedIn)
        bench.connections.execute(.closeLinksNow)

        #expect(await waiting.value == .hostNotReached(reason: "away"))
        await bench.until { bench.ssh.links.count == 1 && bench.ssh.open == 0 }

        #expect(bench.reports == [.trying, .cut])
    }

    /// How a try and a return meet: the app comes back while the try that was under
    /// way at its leaving still is. That try is the return's try: no second login is
    /// asked beside it, whoever asks waits for it, its link is kept and handed out,
    /// and the leaving waits for it no more.
    @Test func aReturnMeetsTheTryThatWasLeftUnderWay() async throws {
        let agent = bench.asker()
        let first = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        #expect(bench.closings == 0)

        bench.timing.elapse(.seconds(1))
        bench.connections.execute(.there)

        // The leaving has nothing left to wait for.
        #expect(bench.closings == 1)

        // Whoever follows the machine's agent asks for the connection, and so does somebody else: one try.
        let returning = bench.asker()
        let third = Task { await returning.whenOpen() }
        let tab = bench.asker()
        let second = Task { await tab.whenOpen() }

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.ssh.held == 1)

        // The two seconds of the leaving pass: the try is not cut.
        bench.timing.elapse(.seconds(2))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.held == 1)
        #expect(bench.reports == [.trying])

        bench.ssh.answer(.loggedIn)

        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(await third.value == nil)
        #expect(bench.ssh.links.count == 1 && bench.ssh.open == 1)
        #expect(bench.reports == [.trying, .opened])

        _ = try await tab.run(line: "attach")

        #expect(bench.link.programs.count == 1)
    }

    /// And left once more during that try, it is waited for anew.
    @Test func aTryThatIsLeftASecondTimeIsWaitedForAnew() async throws {
        let agent = bench.asker()
        let waiting = Task { await agent.whenOpen() }

        await bench.until { bench.ssh.held == 1 }
        bench.leave()
        bench.connections.execute(.there)
        bench.leave()
        await bench.until { bench.timing.waits.filter { $0 == .seconds(2) }.count == 2 }

        #expect(bench.closings == 1)

        bench.timing.elapse(.seconds(2))
        await bench.until { bench.closings == 2 }

        #expect(bench.reports == [.trying, .cut])
        #expect(await waiting.value == .hostNotReached(reason: "away"))
    }

    // MARK: Whatever was under way

    /// What can be under way when the app is left.
    enum UnderWay: String, CaseIterable, Sendable {
        case nothing
        case aTryTheMachineTakesInTime
        case aTryThatFails
        case aTryThatNeverAnswers
        case aLinkNothingRides
        case aLinkWithAProgramThatHasSentAll
        case aLinkWithAProgramWhoseWordsDoNotLeave
        case aProof
        case aProgramBeingStarted
        case aProgramTheMachineStartsInThatMoment

        /// How many links the machine makes of it.
        var links: Int {
            switch self {
            case .nothing, .aTryThatFails, .aTryThatNeverAnswers: 0
            default: 1
            }
        }
    }

    /// After leaving, whatever was under way, as many links are closed as were
    /// opened, within the limit, and the owner says that they are closed only then.
    @Test(arguments: UnderWay.allCases)
    func afterLeavingAsManyLinksAreClosedAsWereOpenedWithinTheLimit(underWay: UnderWay) async throws {
        let agent = bench.asker()
        var held: [Any] = []

        switch underWay {
        case .nothing:
            break

        case .aTryTheMachineTakesInTime, .aTryThatFails, .aTryThatNeverAnswers:
            held.append(Task { await agent.whenOpen() })
            await bench.until { bench.ssh.held == 1 }

        case .aLinkNothingRides:
            await bench.open(agent)

        case .aLinkWithAProgramThatHasSentAll:
            await bench.open(agent)
            held.append(try await agent.run(line: "connect"))

        case .aLinkWithAProgramWhoseWordsDoNotLeave:
            let link = await bench.open(agent)
            let program = try await agent.run(line: "connect")

            try #require(link.programs.first).holdWhatIsSent()
            program.transport.send([1, 2, 3])
            held.append(program)

        case .aProof:
            let link = await bench.open(agent)

            agent.doubt()
            await bench.until { link.proving == 1 }

        case .aProgramBeingStarted, .aProgramTheMachineStartsInThatMoment:
            let link = await bench.open(agent)

            link.holdRuns()
            held.append(Task { try? await agent.run(line: "connect") })
            await bench.until { link.running == 1 }

            if underWay == .aProgramTheMachineStartsInThatMoment {
                link.start(.program)
            }
        }

        let moment = bench.timing.now

        bench.leave()
        await bench.until { bench.timing.waits.contains(.seconds(2)) || bench.closings == 1 }

        // What the machine does within the time the leaving has.
        switch underWay {
        case .aTryTheMachineTakesInTime:
            bench.timing.elapse(.seconds(1))
            bench.ssh.answer(.loggedIn)

        case .aTryThatFails:
            bench.timing.elapse(.seconds(1))
            bench.ssh.answer(.trouble(.noAnswer))

        case .aTryThatNeverAnswers, .aLinkWithAProgramWhoseWordsDoNotLeave:
            try await Task.sleep(for: .milliseconds(20))

            #expect(bench.closings == 0)

        case .nothing, .aLinkNothingRides, .aLinkWithAProgramThatHasSentAll, .aProof, .aProgramBeingStarted, .aProgramTheMachineStartsInThatMoment:
            break
        }

        // Whatever is not done by then is ended when the two seconds are over.
        bench.timing.elapse(moment + .seconds(2) - bench.timing.now)
        await bench.until { bench.closings == 1 }

        #expect(bench.timing.now == moment + .seconds(2))

        await bench.until { bench.ssh.held == 0 && bench.ssh.links.count == underWay.links && bench.ssh.open == 0 }

        // A program the machine started in that moment was closed again.
        if underWay == .aProgramTheMachineStartsInThatMoment {
            #expect(bench.link.programs.map(\.isClosed) == [true])
        }

        // And nothing is made afterwards, however long the app is away.
        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == (underWay == .nothing ? 0 : 1))
        #expect(bench.ssh.links.count == underWay.links)
        #expect(bench.ssh.open == 0)
        #expect(bench.timing.waiting == 0)
        #expect(bench.closings == 1)

        _ = held
    }

    // MARK: Coming back

    /// The return comes before anything connects: told that the app is there, the
    /// connection is made again for whoever asks.
    @Test func theReturnComesBeforeAnythingConnects() async throws {
        let agent = bench.asker()
        let old = await bench.open(agent)

        bench.leave()

        #expect(await agent.whenOpen() == .hostNotReached(reason: "away"))

        bench.connections.execute(.there)

        let new = await bench.open(agent)

        await bench.until { old.isClosed }

        #expect(new !== old)
        #expect(!new.isClosed)
        #expect(bench.ssh.asked.count == 2)
        #expect(bench.reports == [.trying, .opened, .trying, .opened])
    }

    /// Leaving and returning within a second on a network that answers slowly. The
    /// old link is taken out and still closing, a new one is made beside it, and the
    /// doubts that come late from what rode the old one do not touch the new one.
    @Test func leavingAndReturningWithinASecondOnASlowNetwork() async throws {
        let agent = bench.asker()
        let tab = bench.asker()
        let old = await bench.open(agent)

        #expect(await tab.whenOpen() == nil)

        let catalog = try await agent.run(line: "connect")
        let session = try await tab.run(line: "attach")

        for program in old.programs {
            program.holdWhatIsSent()
            program.holdItsEnd()
        }

        // Leaving: the tab says `close` to its session, and the agent's channel ends.
        // On the slow network neither has left yet.
        session.transport.send(Array("close\n".utf8))
        session.transport.close()
        catalog.transport.close()
        bench.leave()

        await bench.until { bench.timing.waits.contains(.seconds(2)) }

        #expect(!old.isClosed)
        #expect(await agent.whenOpen() == .hostNotReached(reason: "away"))

        // Back within a second: the agent is followed anew and the tab attaches anew,
        // each asking with a way of its own, as a new channel and a new client do.
        bench.timing.elapse(.milliseconds(600))
        bench.connections.execute(.there)

        let nextAgent = bench.asker()
        let nextTab = bench.asker()
        let new = await bench.open(nextAgent)

        #expect(await nextTab.whenOpen() == nil)
        #expect(new !== old)
        #expect(!old.isClosed)
        #expect(bench.ssh.links.count == 2)

        let attached = try await nextTab.run(line: "attach")

        // The old programs are asked how they ended. No status came on the slow
        // network, so nothing is known of them, which is no cut; and what asked
        // doubts the connection it rode.
        let asking = Task {
            await (catalog.ending(within: .seconds(2)).how, session.ending(within: .seconds(2)).how)
        }

        await bench.until { old.programs.first?.waitingForItsEnd == 1 }

        for program in old.programs {
            program.runOutOfTime()
        }

        let (ofTheCatalog, ofTheSession) = await asking.value

        #expect(ofTheCatalog == .unknown)
        #expect(ofTheSession == .unknown)

        agent.doubt()
        tab.doubt()

        try await Task.sleep(for: .milliseconds(20))

        // The new link is not in doubt: nothing has it proven, and typing goes on.
        #expect(new.proofs.isEmpty)
        #expect(bench.reports == [.trying, .opened, .trying, .opened])

        attached.transport.send(Array("ls\n".utf8))

        #expect(new.programs.first?.sent == Array("ls\n".utf8))

        // The old link is closed when its two seconds are over, and the new one stays.
        #expect(bench.closings == 0)

        bench.timing.elapse(.milliseconds(1400))
        await bench.until { bench.closings == 1 }

        #expect(old.isClosed)
        #expect(!new.isClosed)
        #expect(bench.ssh.open == 1)
    }

    /// Leaving a second time while the links of the first are still closing closes
    /// them all, and says so once none is left.
    @Test func leavingTwiceInARowClosesTheLinksOfBoth() async throws {
        let agent = bench.asker()
        let first = await bench.open(agent)
        let program = try await agent.run(line: "connect")

        try #require(first.programs.first).holdWhatIsSent()
        program.transport.send([1])
        bench.leave()

        await bench.until { bench.timing.waits.contains(.seconds(2)) }
        bench.timing.elapse(.seconds(1))
        bench.connections.execute(.there)

        let second = await bench.open(bench.asker())

        bench.leave()
        await bench.until { second.isClosed }

        #expect(!first.isClosed)
        #expect(bench.closings == 0)

        bench.timing.elapse(.seconds(1))
        await bench.until { bench.closings == 1 }

        #expect(first.isClosed)
        #expect(bench.ssh.open == 0)
    }
}
