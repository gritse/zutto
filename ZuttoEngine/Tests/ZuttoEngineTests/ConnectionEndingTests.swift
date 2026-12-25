//
//  ConnectionEndingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// When a link ends, on a played link and on time the test moves: when the network or
/// the machine says so, when the machine's record changed or went, and when no
/// program has ridden it for half a minute. (After a proof that failed:
/// `ConnectionDoubtTests`. At leaving: `LeavingTests`.) Nothing is made in its place
/// until somebody asks.
@MainActor
struct ConnectionEndingTests {
    private let bench = ConnectionBench()

    @Test(arguments: [SSHLinkEnd.machineClosed, .broke("NIOSSHError")])
    func aLinkTheNetworkOrTheMachineEndedIsGone(end: SSHLinkEnd) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.tell(.ended(end))
        await bench.until { bench.reports.last == .ended(end) }

        // Nothing makes another by itself.
        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.ssh.asked.count == 1)
        #expect(bench.timing.waiting == 0)

        // The next who asks does.
        let next = await bench.open(agent)

        #expect(next !== link)
        #expect(bench.reports == [.trying, .opened, .ended(end), .trying, .opened])
    }

    @Test func aLinkWhoseMachineChangedOrWentIsClosedAtOnce() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "connect")

        bench.connections.execute(.end(connection: 1))

        // In order: it is the person's own doing, and the link is not in doubt.
        #expect(link.isClosed)
        #expect(!link.isGivenUp)
        #expect(await agent.whenOpen() == .hostNotReached(reason: "connectionOver"))

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionOver")) {
            try await agent.run(line: "connect")
        }

        // What rode it was closed here: nothing is known of it, and it is no cut.
        #expect(await program.ending(within: .seconds(2)).how == .unknown)

        // It reports nothing any more, and its doubts are dropped.
        agent.doubt()

        #expect(bench.reports == [.trying, .opened])
        #expect(bench.connections.asker(for: ConnectionBench.machine) == nil)
    }

    /// A link that is in doubt when its machine goes or changes is given up: what
    /// was sent on it may not have arrived, and is not to arrive later. It is in
    /// doubt while it is being proven, whatever began the proof.
    @Test(arguments: ["somebody doubted it", "a closed program without the machine's word"])
    func aLinkInDoubtWhoseMachineChangedOrWentIsGivenUp(why: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        if why == "somebody doubted it" {
            agent.doubt()
        } else {
            let program = try await agent.run(line: "attach")
            let played = try #require(link.programs.first)

            played.holdItsEnd()
            program.transport.close()
            await bench.until { played.waitingForItsEnd == 1 }
            played.runOutOfTime()
        }

        await bench.until { link.proving == 1 }
        bench.connections.execute(.end(connection: 1))

        #expect(link.isClosed)
        #expect(link.isGivenUp)
    }

    @Test func aTryForAMachineThatChangedOrWentIsGivenUp() async throws {
        let agent = bench.asker()

        async let answer = agent.whenOpen()

        await bench.until { bench.ssh.held == 1 }
        bench.renew()

        #expect(await answer == .hostNotReached(reason: "connectionOver"))
        await bench.until { bench.ssh.held == 0 }

        #expect(bench.ssh.links.isEmpty)
    }

    /// A link is let go when no program has ridden it for half a minute.
    @Test func aLinkNothingRidesIsLetGoAfterHalfAMinute() async throws {
        let link = await bench.open(bench.asker())

        await bench.elapse(.seconds(29), afterWaits: 1)

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)

        bench.timing.elapse(.seconds(1))
        await bench.until { bench.reports.last == .rested }

        // In order: nothing rides it, so nothing waits on it.
        #expect(link.isClosed)
        #expect(!link.isGivenUp)
        #expect(bench.timing.waits == [.seconds(30)])
        #expect(ConnectionTimes().idle == .seconds(30))

        // Nothing makes another by itself, and the next who asks does.
        #expect(bench.ssh.asked.count == 1)

        await bench.open(bench.asker())

        #expect(bench.ssh.links.count == 2)
        #expect(bench.reports == [.trying, .opened, .rested, .trying, .opened])
    }

    @Test func aLinkAProgramRidesIsKeptHoweverLong() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "connect")

        await bench.until { bench.timing.waiting == 0 }
        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)

        // Once it said how it ended, the half minute begins.
        try #require(link.programs.first).end(.exited(0))

        #expect(await program.ending(within: .seconds(2)).how == .exited(0))

        await bench.elapse(.seconds(29), afterWaits: 2)

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)

        bench.timing.elapse(.seconds(1))
        await bench.until { link.isClosed }

        #expect(bench.reports.last == .rested)
    }

    /// A program that is run in the very turn in which the half minute ends is run,
    /// and the link is not let go under it.
    @Test func aProgramRunInTheTurnTheHalfMinuteEndsKeepsTheLink() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        await bench.until { bench.timing.waiting == 1 }
        bench.timing.elapse(.seconds(30))

        let program = try await agent.run(line: "connect")

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(link.programs.count == 1)
        #expect(bench.reports == [.trying, .opened])

        _ = program
    }

    /// A program that was closed twice, asked how it ended and then let go of rode
    /// once: the link rests after it as after any.
    @Test func aProgramThatWasClosedTwiceAndLetGoOfRodeOnce() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        var program: (any MachineProgram)? = try await agent.run(line: "attach")

        program?.transport.close()
        program?.transport.close()

        #expect(await program?.ending(within: .seconds(2)).how == .exited(0))

        program = nil

        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }

        #expect(bench.reports == [.trying, .opened, .rested])
    }

    /// A program that was closed rides until the last it was sent has left: the link
    /// is not let go while that still waits.
    @Test func aProgramThatWasClosedRidesUntilWhatItWasSentHasLeft() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        played.holdWhatIsSent()
        program.transport.send(Array("close\n".utf8))
        program.transport.close()

        await bench.until { played.draining == 1 }
        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.timing.waiting == 0)

        played.drain()
        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }
    }

    /// And it rides until the machine said how it ended, or did not in the time a
    /// closed program has: the link is not let go under words that may not have
    /// arrived. Without the machine's word the link is in doubt, and rests only once
    /// it proved itself.
    @Test(arguments: ["the machine says how it ended", "the machine does not say so in time"])
    func aProgramThatWasClosedRidesUntilTheMachineSaidHowItEnded(how: String) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")
        let played = try #require(link.programs.first)

        played.holdItsEnd()
        program.transport.close()

        await bench.until { played.waitingForItsEnd == 1 }
        bench.timing.elapse(.seconds(3600))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)
        #expect(bench.timing.waiting == 0)
        #expect(played.asked == [SSHLimits().closing])

        guard how == "the machine says how it ended" else {
            played.runOutOfTime()
            await bench.until { link.proving == 1 }

            #expect(bench.timing.waiting == 0)

            link.prove(true)
            await bench.elapse(.seconds(30), afterWaits: 2)
            await bench.until { link.isClosed }

            #expect(!link.isGivenUp)
            #expect(bench.reports == [.trying, .opened, .doubted, .proven, .rested])

            return
        }

        played.end(.exited(0))
        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }

        #expect(bench.reports == [.trying, .opened, .rested])
    }

    @Test func aProgramThatWasClosedRidesNoMore() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let first = try await agent.run(line: "connect")
        let second = try await agent.run(line: "attach")

        first.transport.close()

        // The other still rides.
        try await Task.sleep(for: .milliseconds(20))

        #expect(bench.timing.waiting == 0)

        second.transport.close()

        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }
    }

    /// Whoever is told that the link is there is about to ride it: the half minute
    /// counts from then.
    @Test func askingForTheLinkCountsTheHalfMinuteAnew() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        await bench.elapse(.seconds(20), afterWaits: 1)

        #expect(await agent.whenOpen() == nil)

        await bench.elapse(.seconds(20), afterWaits: 2)

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)

        bench.timing.elapse(.seconds(10))
        await bench.until { link.isClosed }
    }

    /// A program that is being started rides already: the link is not let go under it.
    @Test func aLinkIsNotLetGoWhileAProgramIsBeingStarted() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.holdRuns()

        async let program = agent.run(line: "connect")

        await bench.until { link.running == 1 }
        await bench.until { bench.timing.waiting == 0 }
        bench.timing.elapse(.seconds(60))

        try await Task.sleep(for: .milliseconds(20))

        #expect(!link.isClosed)

        link.start(.program)
        _ = try await program

        #expect(link.programs.count == 1)
    }

    /// A machine that refused a program leaves the link with nothing riding it.
    @Test func aRefusedProgramLeavesTheLinkToRest() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.willRun(.trouble(.channelRefused))

        _ = try? await agent.run(line: "attach")

        await bench.elapse(.seconds(30), afterWaits: 2)
        await bench.until { link.isClosed }

        #expect(bench.reports.last == .rested)
    }
}
