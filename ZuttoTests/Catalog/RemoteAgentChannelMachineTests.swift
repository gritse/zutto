//
//  RemoteAgentChannelMachineTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The channel to a machine's agent over an app's way to the machine that is no
/// `ssh`: a machine a test plays (`FakeMachineConnection`). What the channel asks of
/// the way, in which order and with which words, and what it makes of each thing the
/// way can answer. The same through the Mac's `ssh` is in `RemoteAgentChannelTests`
/// and the suites beside it.
@MainActor
struct RemoteAgentChannelMachineTests {
    private static let hello = Array(LinkSSH.agentHello().utf8) + [UInt8(ascii: "\n")]

    private func channel(
        on machine: FakeMachineConnection,
        kind: RemoteMachineKind = .mac,
        helloLimit: Duration = .seconds(20),
        endLimit: Duration = .seconds(20)
    ) -> RemoteAgentChannel {
        RemoteAgentChannel(name: "Work", kind: kind, connection: machine, build: .tests, helloLimit: helloLimit, endLimit: endLimit)
    }

    /// A machine whose agent answers `hello` on every program that is run.
    private func answering() -> FakeMachineConnection {
        let machine = FakeMachineConnection()

        machine.onRun = { program, _ in
            program.peer.send(Self.hello)
        }

        return machine
    }

    /// What a program was sent, read as it comes.
    @MainActor
    private final class Sent {
        var bytes: [UInt8] = []
        var hasEnded = false

        init(to program: FakeMachineProgram) {
            Task {
                for await chunk in program.peer.received {
                    self.bytes += chunk
                }

                self.hasEnded = true
            }
        }
    }

    // MARK: What is asked of the way

    @Test(arguments: [RemoteMachineKind.mac, .linux])
    func theAgentsConnectIsRunOnceTheConnectionIsThereAndSaidHello(kind: RemoteMachineKind) async throws {
        let machine = answering()
        let channel = channel(on: machine, kind: kind)

        _ = try await channel.connect()

        let program = try #require(machine.programs.first)
        let sent = Sent(to: program)

        await waitUntil { !sent.bytes.isEmpty }

        #expect(machine.calls == [.whenOpen, .run(.connect(on: kind, of: .tests))])
        #expect(sent.bytes == DaemonLine.encoded(CatalogRequest.hello()))

        // The app closes its end, and the program ends as one whose input did.
        channel.disconnect()

        await waitUntil { sent.hasEnded }

        program.end(.exited(SessionExitStatus.done))

        #expect(sent.hasEnded)
        #expect(machine.calls.count == 2)
    }

    /// The machine is not reached: for why, and nothing is run on it.
    @Test(arguments: [
        (SessionLaunchError.hostNotReached(reason: "no route to the machine"), "no route to the machine"),
        (.timedOut, SessionLaunchError.timedOut.message),
    ])
    func aMachineNotReachedRunsNothing(failure: SessionLaunchError, reason: String) async {
        let machine = FakeMachineConnection()

        machine.failure = failure

        await #expect(throws: CatalogTrouble.notReached(reason)) {
            _ = try await channel(on: machine).connect()
        }

        #expect(machine.calls == [.whenOpen])
    }

    /// The way runs no program, as a machine that refuses one more: not reached, for
    /// why, and the connection is as good as it was.
    @Test func aProgramThatIsNotRunIsAMachineNotReached() async {
        let machine = FakeMachineConnection()

        machine.runFailure = .sessionsRefused

        await #expect(throws: CatalogTrouble.notReached(SessionLaunchError.sessionsRefused.message)) {
            _ = try await channel(on: machine).connect()
        }

        #expect(machine.calls == [.whenOpen, .run(.connect(on: .mac, of: .tests))])
    }

    // MARK: Before hello

    /// A Linux machine's agent of a build below the least is too old; its program is
    /// let go, which ends it as one whose input ended, and that end, which says
    /// nothing, puts nothing in doubt. A program that was not let go would stay, and
    /// its end not be known in time.
    @Test func anAgentTooOldIsSaidSoAndItsProgramLetGo() async throws {
        let machine = FakeMachineConnection()
        let letGo = Collected<Bool>()

        machine.onRun = { program, _ in
            program.peer.send(Array(LinkSSH.agentHello(number: LinuxAgent.least - 1).utf8) + [UInt8(ascii: "\n")])

            Task {
                for await _ in program.peer.received {}

                letGo.add(true)
                program.end(.exited(SessionExitStatus.done))
            }
        }

        await #expect(throws: CatalogTrouble.tooOld) {
            _ = try await channel(on: machine, kind: .linux, endLimit: .seconds(2)).connect()
        }

        #expect(letGo.all == [true])
        #expect(machine.calls == [.whenOpen, .run(.connect(on: .linux, of: .tests))])
    }

    /// A machine that says nothing in time gave no answer; its program is let go,
    /// and as nothing says how that ended either, the connection is in doubt.
    @Test func aMachineThatSaysNothingGaveNoAnswerAndItsConnectionIsInDoubt() async throws {
        let machine = FakeMachineConnection()

        await #expect(throws: CatalogTrouble.noAnswer) {
            _ = try await channel(on: machine, helloLimit: .milliseconds(200), endLimit: .milliseconds(200)).connect()
        }

        let sent = Sent(to: try #require(machine.programs.first))

        await waitUntil { sent.hasEnded }

        #expect(sent.hasEnded)
        #expect(machine.calls == [.whenOpen, .run(.connect(on: .mac, of: .tests)), .doubt])
    }

    @Test(arguments: [
        (RemoteEnding.exited(127), CatalogTrouble.notInstalled, false),
        (.exited(69), .agentNotRunning, false),
        (.exited(255), .notReached("gone"), true),
        (.cutShort, .notReached("gone"), true),
    ])
    func aProgramThatEndsBeforeHelloSaysWhy(ending: RemoteEnding, trouble: CatalogTrouble, doubted: Bool) async {
        let machine = FakeMachineConnection()

        machine.onRun = { program, _ in
            program.end(ending, said: "gone")
        }

        await #expect(throws: trouble) {
            _ = try await channel(on: machine).connect()
        }

        #expect(machine.calls.contains(.doubt) == doubted)
    }

    // MARK: After hello

    @Test(arguments: [
        (RemoteEnding.exited(0), CatalogTrouble?.none, false),
        (.exited(69), .agentNotRunning, false),
        (.exited(76), .handingOver, false),
        (.exited(255), .notReached("gone"), true),
        (.cutShort, .notReached("gone"), true),
    ])
    func aProgramThatEndsAfterHelloSaysWhyOnTheLines(ending: RemoteEnding, trouble: CatalogTrouble?, doubted: Bool) async throws {
        let machine = answering()
        let lines = RemoteAgentChannelTests.Lines(try await channel(on: machine).connect().lines)

        try #require(machine.programs.first).end(ending, said: "gone")

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        #expect(lines.all == (trouble.map { [.ended($0)] } ?? []))
        #expect(machine.calls.contains(.doubt) == doubted)
    }

    /// The program's output ends and nothing says in time how the program did: the
    /// lines end without a reason, and the connection is in doubt.
    @Test func anEndNotKnownInTimeSaysNothingAndIsInDoubt() async throws {
        let machine = answering()
        let lines = RemoteAgentChannelTests.Lines(try await channel(on: machine, endLimit: .milliseconds(200)).connect().lines)

        try #require(machine.programs.first).endUnsaid()

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        #expect(lines.all == [])
        #expect(machine.calls.last == .doubt)
    }

    /// What the agent tells and answers comes as lines, in order.
    @Test func theAgentsLinesAreHandedOnInOrder() async throws {
        let machine = answering()
        let channel = channel(on: machine)
        let lines = RemoteAgentChannelTests.Lines(try await channel.connect().lines)
        let program = try #require(machine.programs.first)
        let reply = CatalogReply.done(id: 1, revision: 4)

        program.peer.send(DaemonLine.encoded(CatalogEvent.status([:], windows: [:])))
        program.peer.send(DaemonLine.encoded(reply))

        await waitUntil { lines.all.count == 2 }

        #expect(lines.events.count == 1)
        #expect(lines.reply(1) == reply)

        channel.disconnect()
        program.end(.exited(SessionExitStatus.done))

        await waitUntil { lines.hasEnded }

        #expect(lines.all.count == 2)
    }

    /// Whoever gave the connection up knows why: the Mac's channel does not wait for a
    /// program that rode a dead connection to say how it ended, and what it would say
    /// puts the connection that is made next in no doubt.
    @Test func aConnectionGivenUpAsDeadIsReplacedAndEndsAtOnce() async throws {
        let machine = answering()
        let channel = RemoteAgentChannel(name: "Work", kind: .mac, connection: machine, build: .tests, endLimit: .seconds(600), endsAtOnceWhenGivenUp: true)
        let lines = RemoteAgentChannelTests.Lines(try await channel.connect().lines)

        channel.giveUpAsDead()

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        #expect(lines.all == [])
        #expect(machine.calls == [.whenOpen, .run(.connect(on: .mac, of: .tests)), .replace])

        machine.isNumbered = true

        _ = try await channel.connect()

        #expect(machine.made == 2)
        #expect(!machine.calls.contains(.doubt))

        channel.disconnect()
    }

    /// Which connection the machine is reached over is said before its agent answers: the
    /// first and one made anew are not the one from before, and one that was proven is.
    /// A way that does not count them never says that it is the same.
    @Test(arguments: [true, false])
    func theMachineIsSaidToBeReachedOverTheSameConnectionOrANewOne(isNumbered: Bool) async throws {
        let machine = answering()
        let channel = channel(on: machine)
        var said: [Bool] = []

        machine.isNumbered = isNumbered

        _ = try await channel.connect { said.append($0) }

        channel.giveUp()
        _ = try await channel.connect { said.append($0) }

        channel.giveUpAsDead()
        _ = try await channel.connect { said.append($0) }

        #expect(said == [false, isNumbered, false])

        channel.disconnect()
    }

    /// The handler gives a connection up that answers nothing: the machine's
    /// connection is in doubt at once, and the program is let go.
    @Test func aConnectionGivenUpIsInDoubtAndItsProgramLetGo() async throws {
        let machine = answering()
        let channel = channel(on: machine, endLimit: .milliseconds(200))
        let lines = RemoteAgentChannelTests.Lines(try await channel.connect().lines)
        let sent = Sent(to: try #require(machine.programs.first))

        channel.giveUp()

        #expect(machine.calls == [.whenOpen, .run(.connect(on: .mac, of: .tests)), .doubt])

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded && sent.hasEnded }

        #expect(sent.hasEnded)
        #expect(lines.all == [])
    }
}
