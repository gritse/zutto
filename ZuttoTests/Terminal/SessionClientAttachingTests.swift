//
//  SessionClientAttachingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A client attached to a session on a machine over an app's way to it that is no
/// `ssh`: a machine a test plays (`FakeMachineConnection`), whose programs the test
/// speaks for. What the client asks of the way and when, what a tab has lost by each
/// thing the way can answer, and what a way that takes a moment to run a program
/// shows, which `ssh` on the Mac never does. The same through the Mac's `ssh` is in
/// `RemoteSessionLauncherTests` and `RemoteSessionLauncherEndingTests`.
@MainActor
struct SessionClientAttachingTests {
    private static let socket = "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"

    /// What the app that attaches names itself.
    private static let zutto = "a test's Zutto"

    /// A client attached to the suite's session.
    private func attach(through machine: FakeMachineConnection, on kind: RemoteMachineKind = .mac, helloTimeout: Duration = .seconds(20)) -> SessionClient {
        attach(to: Self.socket, through: machine, on: kind, helloTimeout: helloTimeout)
    }

    /// - Parameters:
    ///   - socket: The session's socket, or `nil` for a session the catalog does not
    ///     have.
    ///   - takingBack: Whether the session is taken from another Zutto's window.
    private func attach(
        to socket: String?,
        through machine: FakeMachineConnection,
        on kind: RemoteMachineKind = .mac,
        takingBack: Bool = false,
        helloTimeout: Duration = .seconds(20)
    ) -> SessionClient {
        SessionClient.attached(
            to: socket,
            named: "a test's session",
            on: kind,
            through: machine,
            of: .tests,
            zutto: Self.zutto,
            takingBack: takingBack,
            helloTimeout: helloTimeout
        )
    }

    /// The loss of a client, once it has one.
    private func loss(of client: SessionClient) async -> SessionLoss? {
        await waitUntil(timeout: .seconds(20)) { client.loss != nil }

        return client.loss
    }

    /// Lets through what waits at it, once the test says.
    private final class Gate {
        private let (waiting, opening) = AsyncStream.makeStream(of: Void.self)

        func wait() async {
            for await _ in waiting {}
        }

        func open() {
            opening.finish()
        }
    }

    // MARK: What is asked of the way

    /// A session the catalog does not have is lost as unreachable at once, and the
    /// machine is asked nothing.
    @Test func aSessionWithoutASocketIsUnreachableAndAsksNothingOfTheMachine() async {
        let machine = FakeMachineConnection()
        let client = attach(to: nil, through: machine)

        #expect(client.loss == .unreachable)

        try? await Task.sleep(for: .milliseconds(50))

        #expect(machine.calls == [])
    }

    @Test(arguments: [RemoteMachineKind.mac, .linux])
    func theAgentsAttachIsRunOnceTheConnectionIsThereAndSaysAHelloOfTheZuttoHandedIn(kind: RemoteMachineKind) async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine, on: kind)

        await waitUntil { machine.programs.count == 1 }

        let session = WirePeer(try #require(machine.programs.first).peer)

        await waitUntil { session.frameCount > 0 }

        #expect(machine.calls == [.whenOpen, .run(.attach(Self.socket, on: kind, of: .tests))])
        #expect(try session.requests().first == .hello(WireHello.current.naming(zutto: Self.zutto, keepingOthers: true)))
        #expect(client.reconnectsWhenLost)
        #expect(!client.isOnThisMac)
        #expect(client.loss == nil)

        client.close()

        await waitUntil { session.hasEnded }

        #expect(session.hasEnded)
        #expect(machine.calls.count == 2)
    }

    /// An app that takes pictures says how many bytes of them; one that says nothing
    /// is as one from before there were any (the test below).
    @Test func anAttachSaysHowManyBytesOfPicturesItsAppTakes() {
        let client = SessionClient.attached(
            to: nil,
            named: "a test's session",
            on: .linux,
            through: FakeMachineConnection(),
            of: .tests,
            zutto: Self.zutto,
            takingBack: false,
            pictureBytes: 2 << 20,
            helloTimeout: .seconds(20)
        )

        #expect(client.hello == WireHello.current.naming(zutto: Self.zutto, keepingOthers: true).taking(pictureBytes: 2 << 20))
    }

    /// The `hello` is made here, of what the app names itself and of whether it
    /// takes the session back: an attach keeps another Zutto's window unless it says
    /// that it takes the session from it.
    @Test(arguments: [false, true])
    func anAttachNamesItsZuttoAndKeepsAnothersWindowUnlessItTakesTheSessionBack(takingBack: Bool) async throws {
        let machine = FakeMachineConnection()
        let client = attach(to: Self.socket, through: machine, takingBack: takingBack)

        await waitUntil { machine.programs.count == 1 }

        let session = WirePeer(try #require(machine.programs.first).peer)

        await waitUntil { session.frameCount > 0 }

        guard case .hello(let hello) = try session.requests().first else {
            Issue.record("The client said no hello first")

            return
        }

        #expect(hello.zutto == Self.zutto)
        #expect(hello.keepsOthers == (takingBack ? nil : true))
        #expect(hello.pictureBytes == nil)
        #expect(hello == WireHello.current.naming(zutto: Self.zutto, keepingOthers: !takingBack))

        client.close()
    }

    /// The machine is not reached: the tab could not reach its session, for why, and
    /// nothing is run.
    @Test func aMachineNotReachedCouldNotReachTheSessionAndRunsNothing() async {
        let machine = FakeMachineConnection()
        let failure = SessionLaunchError.hostNotReached(reason: "no route to the machine")

        machine.failure = failure

        #expect(await loss(of: attach(through: machine)) == .couldNotReach(failure))
        #expect(machine.calls == [.whenOpen])
    }

    /// The way runs no program, as a machine that refuses one more session on a
    /// connection that works: the tab says so, and nothing is in doubt.
    @Test func aProgramThatIsNotRunCouldNotReachTheSession() async {
        let machine = FakeMachineConnection()

        machine.runFailure = .sessionsRefused

        #expect(await loss(of: attach(through: machine)) == .couldNotReach(.sessionsRefused))
        #expect(machine.calls == [.whenOpen, .run(.attach(Self.socket, on: .mac, of: .tests))])
    }

    // MARK: A tab closed meanwhile

    /// The tab closes while the machine is being reached: nothing is run for it.
    @Test func aTabClosedWhileTheConnectionOpensRunsNothing() async {
        let machine = FakeMachineConnection()
        let gate = Gate()

        machine.beforeOpening = gate.wait

        let client = attach(through: machine)

        await waitUntil { machine.calls == [.whenOpen] }
        client.close()
        gate.open()

        try? await Task.sleep(for: .milliseconds(100))

        #expect(machine.calls == [.whenOpen])
        #expect(machine.programs.isEmpty)
        #expect(client.loss == nil)
    }

    /// The tab closes while the way is still starting the program, which `ssh` on the
    /// Mac never waits for: the program that comes then is let go at once, with
    /// nothing said on it, nothing is lost, and nothing is in doubt.
    @Test func aTabClosedWhileItsProgramIsStartedHasItLetGoAtOnce() async throws {
        let machine = FakeMachineConnection()
        let gate = Gate()

        machine.beforeRunning = gate.wait

        let client = attach(through: machine, helloTimeout: .milliseconds(200))
        let run = FakeMachineConnection.Call.run(.attach(Self.socket, on: .mac, of: .tests))

        await waitUntil { machine.calls == [.whenOpen, run] }
        client.close()
        gate.open()

        await waitUntil { machine.programs.count == 1 }

        let session = WirePeer(try #require(machine.programs.first).peer)

        await waitUntil { session.hasEnded }

        // Past the time the session had to say `hello`, which nobody waits for now.
        try? await Task.sleep(for: .milliseconds(400))

        #expect(session.hasEnded)
        #expect(session.frameCount == 0)
        #expect(client.loss == nil)
        #expect(machine.calls == [.whenOpen, run])
    }

    /// The tab closes while its program runs: nobody is asked how the program ended,
    /// and its end puts nothing in doubt.
    @Test func aTabClosedWhileItsProgramRunsLosesNothingAndDoubtsNothing() async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine)

        await waitUntil { machine.programs.count == 1 }

        let program = try #require(machine.programs.first)

        client.close()
        program.end(.cutShort, said: "gone")

        try? await Task.sleep(for: .milliseconds(200))

        #expect(client.loss == nil)
        #expect(!machine.calls.contains(.doubt))
    }

    // MARK: How the program ends

    /// A session that says no `hello` in time does not answer, over a way that may
    /// be slow, and the machine's connection is in doubt. The program is let go.
    @Test func aSessionThatSaysNoHelloInTimeDoesNotAnswerAndTheConnectionIsInDoubt() async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine, helloTimeout: .milliseconds(200))

        #expect(await loss(of: client) == .noAnswer)

        let session = WirePeer(try #require(machine.programs.first).peer)

        await waitUntil { session.hasEnded }

        #expect(session.hasEnded)
        #expect(machine.calls.last == .doubt)
    }

    @Test(arguments: [
        (RemoteEnding.exited(69), false, SessionLoss.unreachable, false),
        (.exited(0), false, .connectionLost, false),
        (.exited(75), false, .noAnswer, false),
        (.exited(127), false, .couldNotReach(.agentMissing(.mac)), false),
        (.exited(255), false, .couldNotReach(.hostNotReached(reason: "gone")), true),
        (.cutShort, false, .couldNotReach(.hostNotReached(reason: "gone")), true),
        (.exited(0), true, .sessionEnded, false),
        (.exited(71), true, .connectionLost, false),
        (.exited(255), true, .connectionLost, true),
        (.cutShort, true, .connectionLost, true),
    ])
    func eachWayTheProgramEndsIsWhatTheTabHasLost(ending: RemoteEnding, greeted: Bool, loss: SessionLoss, doubted: Bool) async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine)

        await waitUntil { machine.programs.count == 1 }

        let program = try #require(machine.programs.first)

        if greeted {
            program.peer.send(LinkSSH.sessionHello)

            await waitUntil { client.state.hasSessionHello }
        }

        program.end(ending, said: "gone")

        #expect(await self.loss(of: client) == loss)
        #expect(machine.calls.contains(.doubt) == doubted)
    }

    /// The program's output ends and nothing says in time how the program did: the
    /// connection is lost, the session not known to be gone, and the machine's
    /// connection in doubt.
    @Test(arguments: [false, true])
    func anEndNotKnownInTimeIsAConnectionLostAndInDoubt(greeted: Bool) async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine)

        await waitUntil { machine.programs.count == 1 }

        let program = try #require(machine.programs.first)

        if greeted {
            program.peer.send(LinkSSH.sessionHello)

            await waitUntil { client.state.hasSessionHello }
        }

        program.endUnsaid()

        #expect(await loss(of: client) == .connectionLost)
        #expect(machine.calls.last == .doubt)
    }

    /// What the end says is read as of the machine's kind.
    @Test func aLinuxMachinesProgramThatWasNotFoundSaysSoOfLinux() async throws {
        let machine = FakeMachineConnection()
        let client = attach(through: machine, on: .linux)

        await waitUntil { machine.programs.count == 1 }

        try #require(machine.programs.first).end(.exited(127))

        #expect(await loss(of: client) == .couldNotReach(.agentMissing(.linux)))
    }
}
