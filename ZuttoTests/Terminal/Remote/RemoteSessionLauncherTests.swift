//
//  RemoteSessionLauncherTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The launcher that attaches the tabs of every machine in the list to their holders,
/// through `ssh` and the agent's `attach`: what a tab has lost when the machine is not
/// reached, `ssh` fails, nobody listens, nothing answers or the connection is cut, and
/// what the log calls an error. What it has lost by every other way `ssh` can end,
/// before the session's `hello` and after it, with a holder that is played, is in
/// `RemoteSessionLauncherEndingTests`. `ssh` is stood in for by the words it was to run there,
/// run here through a real shell (`LinkSSH`), with the tests' program behind the
/// agent's link, or ended with a status of the test's; the shared connection by
/// `FakeRemoteConnections`. Its attaching to a holder of a real agent is in
/// `RemoteAgentChannelTests`, and the shared connection it rides in
/// `SSHConnectionTests`.
@Suite(.serialized)
@MainActor
struct RemoteSessionLauncherTests {
    private static let mac = RemoteMachine.sampleMac()
    private static let tab = WorkspaceTab.ID(workspace: 1, number: 1)
    private static let socket = "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
    private static let refused = "ssh: connect to host work-mac port 22: Connection refused"

    /// The launchers the tests made: the app keeps its own for as long as it runs,
    /// and what follows the end of a connection is its launcher's to do.
    private static var launchers: [RemoteSessionLauncher] = []

    private static func attach(
        _ socket: String,
        through ssh: LinkSSH,
        connections: FakeRemoteConnections,
        helloTimeout: Duration = .seconds(20)
    ) -> any ShellRelaying {
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: connections, build: .tests, helloTimeout: helloTimeout)

        launchers.append(launcher)

        return launcher.attach(socket, for: tab, on: mac, takingBack: false)
    }

    /// The loss of a tab, once it has one.
    private static func loss(of attached: any ShellRelaying) async -> SessionLoss? {
        await waitUntil(timeout: .seconds(20)) { attached.loss != nil }

        return attached.loss
    }

    /// `ssh` to a machine whose agent's link is the tests' program, in a home folder
    /// of the test's.
    private static func linked(in sandbox: SessionSandbox, home: TemporaryFolder) throws -> LinkSSH {
        try LinkSSH.link(inHome: home.url.path, to: sandbox.tool)

        return LinkSSH(home: home.url.path, agentSocket: "", catalog: "")
    }

    /// A tab's window names this run of the app in its `hello`, and keeps another
    /// Zutto's window unless the person takes the session back: the two `hello`s a
    /// catalog's tab has always said, which the client now makes of what it is told.
    @Test(arguments: [false, true])
    func aTabsHelloNamesThisZuttoAndTakesTheSessionBackOnlyWhenToldTo(takingBack: Bool) throws {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: FakeRemoteConnections(), build: .tests)

        // A session the catalog does not have: nothing is run for it.
        let client = try #require(launcher.attach(nil, for: Self.tab, on: Self.mac, takingBack: takingBack) as? SessionClient)

        #expect(client.hello == (takingBack ? .thisZutto : .thisZuttoKeepingOthers))
        #expect(client.hello.zutto == ThisZutto.id)
        #expect(client.hello.pictureBytes == 8 << 20)
        #expect(ssh.calls.isEmpty)
    }

    /// The shared connection cannot be made: the tab could not reach its session,
    /// for what `ssh` said, and nothing is run on the machine.
    @Test func machineNotReachedRunsNothing() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let connections = FakeRemoteConnections()

        connections.failures[Self.mac.id] = .hostNotReached(reason: Self.refused)

        let attached = Self.attach(Self.socket, through: ssh, connections: connections)

        #expect(await Self.loss(of: attached) == .couldNotReach(.hostNotReached(reason: Self.refused)))
        #expect(ssh.calls.isEmpty)
    }

    /// The tab closes while the machine is being reached: nothing is run for it.
    @Test func tabClosedBeforeTheConnectionIsOpenRunsNothing() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let connections = FakeRemoteConnections()
        let (gate, opens) = AsyncStream.makeStream(of: Void.self)

        connections.beforeOpening = {
            for await _ in gate {}
        }

        let attached = Self.attach(Self.socket, through: ssh, connections: connections)

        await waitUntil { connections.calls == [.whenOpen(Self.mac)] }
        attached.close()
        opens.finish()
        await waitUntil { connections.answered == 1 }

        #expect(connections.answered == 1)
        #expect(ssh.calls.isEmpty)
        #expect(attached.loss == nil)
    }

    /// `ssh` itself fails (255): nothing came back, so the session is not said to be
    /// gone, and the shared connection is in doubt, to be made anew by the next to
    /// need it.
    @Test func sshThatFailsPutsTheConnectionInDoubt() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let connections = FakeRemoteConnections()

        ssh.scripted[DaemonProgram.attachWord] = .init(status: RemoteStatus.sshFailed, said: Self.refused)

        let loss = await Self.loss(of: Self.attach(Self.socket, through: ssh, connections: connections))

        #expect(loss == .couldNotReach(.hostNotReached(reason: Self.refused)))
        #expect(loss?.saysTheSessionIsGone == false)
        #expect(connections.calls == [.whenOpen(Self.mac), .doubt(Self.mac)])
        #expect(ssh.calls == [.bridge(SSHCommandLine(for: Self.mac).attach(Self.socket, of: .tests))])
    }

    /// No holder listens on the socket (69): the machine answered, so the session is
    /// gone, and the connection is as good as it was.
    @Test func nobodyListeningIsUnreachableAndPutsNothingInDoubt() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let connections = FakeRemoteConnections()

        ssh.scripted[DaemonProgram.attachWord] = .init(status: SessionExitStatus.noSession, said: "zutto-session: no session listens on \(Self.socket)")

        #expect(await Self.loss(of: Self.attach(Self.socket, through: ssh, connections: connections)) == .unreachable)
        #expect(connections.calls == [.whenOpen(Self.mac)])
    }

    /// Something listens on the socket, takes the connection and says nothing: over a
    /// link that may be slow that is a holder that does not answer, and the shared
    /// connection is in doubt.
    @Test func holderThatSaysNothingInTimeDoesNotAnswer() async throws {
        try await SessionSandbox.run { sandbox in
            let home = try TemporaryFolder()
            let ssh = try Self.linked(in: sandbox, home: home)
            let connections = FakeRemoteConnections()
            let socket = sandbox.newSocket()
            let listener = try SessionListener(path: socket)

            defer {
                for descriptor in listener.acceptWaiting() {
                    close(descriptor)
                }

                listener.close()
            }

            let attached = Self.attach(socket, through: ssh, connections: connections, helloTimeout: .milliseconds(500))

            #expect(await Self.loss(of: attached) == .noAnswer)
            #expect(connections.calls.contains(.doubt(Self.mac)))
        }
    }

    /// What carries the connection is cut after the holder said `hello`, as when the
    /// network goes: the tab has lost its connection and nothing more, and the
    /// holder and its shell run on.
    @Test func connectionCutAfterHelloIsLostAndTheHolderRunsOn() async throws {
        try await SessionSandbox.run { sandbox in
            let home = try TemporaryFolder()
            let ssh = try Self.linked(in: sandbox, home: home)
            let connections = FakeRemoteConnections()
            let started = try await sandbox.start()
            let attached = Self.attach(started.socket, through: ssh, connections: connections)
            let client = try #require(attached as? SessionClient)

            attached.resize(to: .sample)
            attached.start(ShellStart(executable: "/bin/cat", name: "cat"))

            await waitUntil(timeout: .seconds(20)) { (attached.processes?.shell ?? 0) > 0 }

            let shell = try #require(attached.processes?.shell)

            sandbox.note(shell: shell, running: "cat")
            #expect(client.state.hasSessionHello)

            let carrier = try #require(ssh.bridged.last)

            SystemByHand.kill(carrier.pid, SIGKILL)

            let loss = await Self.loss(of: attached)

            #expect(loss == .connectionLost)
            #expect(loss?.saysTheSessionIsGone == false)
            #expect(sandbox.isAlive(started.pid))
            #expect(sandbox.isAlive(shell))
        }
    }

    /// What the log calls an error: what somebody has to mend, and a new tab that
    /// did not come up. A machine that went away, a connection that was lost and a
    /// session that is gone are what working on another machine brings, and are noted.
    @Test func onlyWhatThePersonHasToMendIsLoggedAsAnError() {
        let wrong: [SessionLoss] = [
            .couldNotStart(.agentMissing(.linux)), .couldNotReach(.agentTooOld(.linux)), .couldNotReach(.agentMissing(.mac)),
            .couldNotReach(.remoteFailed(command: "connect", status: 71)), .couldNotStart(.startFailed(status: 69, message: "")),
            .couldNotStart(.hostNotReached(reason: "")), .protocolError, .otherVersion,
        ]
        let ordinary: [SessionLoss] = [
            .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced,
            .couldNotReach(.hostNotReached(reason: "ssh: no route")),
        ]

        #expect(wrong.filter(SessionClient.isSomethingWrong) == wrong)
        #expect(ordinary.filter(SessionClient.isSomethingWrong) == [])
    }
}
