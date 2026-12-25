//
//  ConnectionProgramTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// Running a program on the phone's way to a machine (`MachineConnection.run`,
/// `MachineProgram`), on a played link: the limit, what a refusal is, what a link
/// that is gone means, and how a program's end is answered.
@MainActor
struct ConnectionProgramTests {
    private let bench = ConnectionBench()

    /// The agent's own words are run as the one line the machine's shell is handed.
    @Test func theAgentsWordsAreRunAsTheirLine() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let command = AgentCommand.connect(on: .linux, of: .debug)

        _ = try await agent.run(command)

        #expect(link.ran.map(\.line) == [command.line])
        #expect(command.line.hasPrefix("sh -c "))
    }

    /// Asked of `MachineConnection`: `run` has a limit of its own, 5 s, which the link is handed.
    @Test func aProgramIsRunWithinFiveSeconds() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        _ = try await agent.run(line: "connect")

        #expect(link.ran.map(\.limit) == [.seconds(5)])
        #expect(ConnectionTimes().run == .seconds(5))
    }

    /// A machine that says nothing within the limit puts the link in doubt, which the
    /// connection sees to itself.
    @Test func aMachineThatDoesNotStartTheProgramInTimePutsTheLinkInDoubt() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.willRun(.trouble(.programNotStarted))

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "programNotStarted")) {
            try await agent.run(line: "connect")
        }

        await bench.until { link.proving == 1 }

        #expect(link.proofs == [.seconds(3)])
        #expect(!link.isClosed)
        #expect(bench.reports == [.trying, .opened, .notRun(.programNotStarted), .doubted])
    }

    /// Asked of `MachineConnection`: a machine that refuses one more program is `sessionsRefused`,
    /// and that says nothing against the link.
    @Test func aMachineThatTakesNoMoreProgramsIsSessionsRefused() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.willRun(.trouble(.channelRefused))

        await #expect(throws: SessionLaunchError.sessionsRefused) {
            try await agent.run(line: "attach")
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(link.proofs.isEmpty)
        #expect(!link.isClosed)

        // It is said as a program that was not run, with why: the link's phase does not tell it.
        #expect(bench.reports == [.trying, .opened, .notRun(.channelRefused)])

        // The link takes the next program as before, and that is said once.
        _ = try await agent.run(line: "attach")
        _ = try await agent.run(line: "attach")

        #expect(link.programs.count == 2)
        #expect(bench.reports == [.trying, .opened, .notRun(.channelRefused), .ran])
    }

    /// A machine that took the channel and refused the command is another trouble,
    /// and no `sessionsRefused`. The link answered, so it stays.
    @Test func aCommandTheMachineRefusesIsAnotherTrouble() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.willRun(.trouble(.commandRefused))

        // A word of its own: the link works, and the machine was reached.
        await #expect(throws: SessionLaunchError.hostNotReached(reason: "commandRefused")) {
            try await agent.run(line: "attach")
        }

        try await Task.sleep(for: .milliseconds(20))

        #expect(link.proofs.isEmpty)
        #expect(!link.isClosed)
        #expect(bench.reports == [.trying, .opened, .notRun(.commandRefused)])
    }

    /// Asked of `MachineConnection`: when no program is run because the link is gone, the link is
    /// dropped, and the next `whenOpen` makes another.
    @Test func aLinkThatIsGoneWhenAProgramIsRunIsDroppedAndTheNextWhoAsksHasAnotherMade() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        // The link says so itself, before its events do.
        link.willRun(.trouble(.ended(.broke("NIOSSHError"))))

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionLost")) {
            try await agent.run(line: "connect")
        }

        #expect(bench.reports == [.trying, .opened, .ended(.broke("NIOSSHError"))])

        // Asked to run on the link it knew, it is told that the link is gone, and nothing is run.
        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionLost")) {
            try await agent.run(line: "connect")
        }

        #expect(link.ran.count == 1)

        let next = await bench.open(agent)

        #expect(next !== link)
        #expect(bench.ssh.asked.count == 2)

        _ = try await agent.run(line: "connect")

        #expect(next.ran.map(\.line) == ["connect"])
    }

    /// A link that ended runs no program, whoever learns of its end first.
    @Test func aLinkTheMachineEndedRunsNoProgram() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        // In the same turn: its events were not read yet.
        link.tell(.ended(.machineClosed))

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionLost")) {
            try await agent.run(line: "connect")
        }

        #expect(link.programs.isEmpty)
        #expect(bench.reports == [.trying, .opened, .ended(.machineClosed)])
    }

    /// Whoever asked for a program and went away, its task cancelled, leaves none
    /// behind on the machine.
    @Test func aProgramWhoseAskerWentAwayIsClosedAgain() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        link.holdRuns()

        let running = Task { () -> SessionLaunchError? in
            do {
                _ = try await agent.run(line: "connect")

                return nil
            } catch {
                return error as? SessionLaunchError
            }
        }

        await bench.until { link.running == 1 }
        running.cancel()
        link.start(.program)

        #expect(await running.value == .hostNotReached(reason: "givenUp"))
        #expect(link.programs.map(\.isClosed) == [true])

        // Nothing rides the link, so it rests.
        await bench.until { bench.timing.waiting == 1 }
    }

    @Test func nothingIsRunForOneWhoWasNotToldThatTheLinkIsThere() async throws {
        let link = await bench.open(bench.asker())
        let stranger = bench.asker()

        await #expect(throws: SessionLaunchError.hostNotReached(reason: "connectionLost")) {
            try await stranger.run(line: "connect")
        }

        #expect(link.ran.isEmpty)
    }

    /// A program's standard input and output are the transport, both ways.
    @Test func theTransportIsTheProgramsInputAndOutput() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "connect")
        let played = try #require(link.programs.first)
        let transport = program.transport

        transport.send(Array("hello\n".utf8))
        played.output(Array("wel".utf8))
        played.output(Array("come\n".utf8))

        #expect(played.sent == Array("hello\n".utf8))

        var received: [UInt8] = []

        for await bytes in transport.received {
            received += bytes

            if received.count == 8 {
                break
            }
        }

        #expect(received == Array("welcome\n".utf8))

        await transport.drained()
        transport.close()

        #expect(played.isClosed)
    }

    /// Asked of `MachineProgram.ending`: a status, with what the program wrote to its standard error
    /// as what was said.
    @Test func aProgramThatEndedWithAStatusSaysItWithWhatItWrote() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "connect")
        let played = try #require(link.programs.first)

        played.complain("zutto-session: nobody listens\n")
        played.end(.exited(69))

        let ending = await program.ending(within: .seconds(2))

        #expect(ending.how == .exited(69))
        #expect(ending.said == "zutto-session: nobody listens\n")
        #expect(played.asked == [.seconds(2)])
    }

    /// Asked of `MachineProgram.ending`: the connection gone, or an end without a status, is
    /// `cutShort` with why.
    @Test(arguments: [
        SSHProgramEnd.cutOff(.linkEnded(.machineClosed)),
        .cutOff(.linkEnded(.broke("NIOSSHError"))),
        .cutOff(.writeFailed("ChannelError")),
        .cutOff(.writeStuck),
        .noStatus,
        .signalled("KILL"),
    ])
    func aProgramWhoseConnectionWentOrThatEndedWithoutAStatusIsCutShort(end: SSHProgramEnd) async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")

        try #require(link.programs.first).end(end)

        let ending = await program.ending(within: .seconds(2))

        #expect(ending.how == .cutShort)
        #expect(!ending.said.isEmpty)
    }

    /// The same as it happens: the machine ends the link under a program.
    @Test func aProgramOnALinkTheMachineEndedIsCutShort() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "attach")

        link.tell(.ended(.machineClosed))

        let ending = await program.ending(within: .seconds(2))

        #expect(ending.how == .cutShort)
        #expect(ending.said == "the connection to the machine ended")
    }

    /// Asked of `MachineProgram.ending`: after a close here, the status if it comes in time, else
    /// `unknown`, never `cutShort`.
    @Test func afterACloseHereTheAnswerIsTheStatusOrUnknown() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)

        // The status came in time.
        let first = try await agent.run(line: "connect")

        first.transport.close()
        try #require(link.programs.first).end(.exited(0))

        #expect(await first.ending(within: .seconds(2)).how == .exited(0))

        // None came, which also has the link prove itself.
        let second = try await agent.run(line: "connect")
        let silent = try #require(link.programs.last)

        link.willProve(true)
        silent.holdItsEnd()
        second.transport.close()

        let asking = Task {
            await second.ending(within: .seconds(2))
        }

        await bench.until { silent.waitingForItsEnd == 2 }
        silent.runOutOfTime()

        let ending = await asking.value

        #expect(ending.how == .unknown)
        #expect(ending.said.isEmpty)
        await bench.until { bench.reports.last == .proven }

        // Its channel ended later than its close, without a status: that is no cut either.
        let third = try await agent.run(line: "connect")

        link.willProve(true)
        third.transport.close()
        try #require(link.programs.last).end(.noStatus)

        #expect(await third.ending(within: .seconds(2)).how == .unknown)
    }

    /// A link the app closed is the same case, as when the app is
    /// left.
    @Test func aProgramOnALinkTheAppClosedIsUnknownAndNeverCutShort() async throws {
        let agent = bench.asker()
        let link = await bench.open(agent)
        let program = try await agent.run(line: "connect")

        bench.connections.execute(.away)
        bench.connections.execute(.closeLinksNow)

        #expect(link.isClosed)
        #expect(await program.ending(within: .seconds(2)).how == .unknown)
    }

    /// A program that has not ended when the limit runs out: nothing is known of it.
    @Test func aProgramThatHasNotEndedInTimeIsUnknown() async throws {
        let agent = bench.asker()

        await bench.open(agent)

        let program = try await agent.run(line: "connect")

        #expect(await program.ending(within: .milliseconds(1)).how == .unknown)
    }

    /// A program nobody holds any more rides no more: the link then rests.
    @Test func aProgramNobodyHoldsRidesNoMore() async throws {
        let agent = bench.asker()

        await bench.open(agent)
        await bench.until { bench.timing.waiting == 1 }

        var program: (any MachineProgram)? = try await agent.run(line: "connect")

        // While it rides, the link does not wait to be let go.
        await bench.until { bench.timing.waiting == 0 }

        _ = program
        program = nil

        await bench.until { bench.timing.waiting == 1 }
    }
}
