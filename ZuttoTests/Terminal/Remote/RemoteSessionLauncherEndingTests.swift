//
//  RemoteSessionLauncherEndingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a tab on another machine has lost by each way the `ssh` that carries its
/// connection can end, and whether the machine's shared connection is in doubt after
/// it: an `ssh` that cannot be started, one that ends before the session's `hello` or
/// after it, with a status, by a signal or with no end anybody hears of in time, and a
/// tab closed meanwhile. The holder is played: `ssh` writes a session's `hello`, or
/// nothing, and ends as the test says (`LinkSSH`); the shared connection is
/// `FakeRemoteConnections`, which stops the test when it is put in doubt off the main
/// actor.
@Suite(.serialized)
@MainActor
struct RemoteSessionLauncherEndingTests {
    private static let mac = RemoteMachine.sampleMac()
    private static let linux = RemoteMachine.sample()
    private static let tab = WorkspaceTab.ID(workspace: 1, number: 1)
    private static let socket = "/tmp/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
    private static let refused = "ssh: connect to host work-mac port 22: Connection refused"
    private static let sessionRefused = "mux_client_request_session: session request failed: Session open refused by peer"

    /// The launchers the tests made, kept as the app keeps its own.
    private static var launchers: [RemoteSessionLauncher] = []

    /// - Parameter machine: The machine the tab is on, or `nil` for the suite's Mac.
    private static func attach(
        through ssh: any SSHRunning,
        connections: FakeRemoteConnections,
        on machine: RemoteMachine? = nil,
        helloTimeout: Duration = .seconds(20)
    ) -> any ShellRelaying {
        let launcher = RemoteSessionLauncher(ssh: ssh, connections: connections, build: .tests, helloTimeout: helloTimeout)

        launchers.append(launcher)

        return launcher.attach(socket, for: tab, on: machine ?? mac, takingBack: false)
    }

    /// `ssh` whose `attach` ends as scripted in place of being run.
    private static func playing(_ scripted: LinkSSH.Scripted) -> LinkSSH {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.attachWord] = scripted

        return ssh
    }

    /// The loss of a tab, once it has one.
    private static func loss(of attached: any ShellRelaying) async -> SessionLoss? {
        await waitUntil(timeout: .seconds(20)) { attached.loss != nil }

        return attached.loss
    }

    /// What the shared connection was asked for a tab: waited for, and put in doubt
    /// or not.
    ///
    /// - Parameter machine: The machine the tab is on, or `nil` for the suite's Mac.
    private static func calls(doubted: Bool, on machine: RemoteMachine? = nil) -> [FakeRemoteConnections.Call] {
        let machine = machine ?? mac

        return [.whenOpen(machine)] + (doubted ? [.doubt(machine)] : [])
    }

    // MARK: Never started

    /// No `ssh` can be started at all: the tab could not reach its session, for what
    /// the system said, and the shared connection is as good as it was.
    @Test func sshThatCannotBeStartedCouldNotReachTheSession() async {
        let ssh = FakeSSH()
        let connections = FakeRemoteConnections()
        let loss = await Self.loss(of: Self.attach(through: ssh, connections: connections))

        #expect(loss == .couldNotReach(.spawn(reason: "FakeSSH starts no program")))
        #expect(loss?.saysTheSessionIsGone == false)
        #expect(ssh.calls == [.bridge(SSHCommandLine(for: Self.mac).attach(Self.socket, of: .tests))])
        #expect(connections.calls == Self.calls(doubted: false))
    }

    // MARK: Before the session's hello

    @Test(arguments: [
        (Int32(0), "", SessionLoss.connectionLost, false),
        (69, "", .unreachable, false),
        (75, "", .noAnswer, false),
        (64, "", .couldNotReach(.agentTooOld(.mac)), false),
        (71, "", .couldNotReach(.remoteFailed(command: "connect", status: 71)), false),
        (126, "", .couldNotReach(.agentMissing(.mac)), false),
        (127, "", .couldNotReach(.agentMissing(.mac)), false),
        (255, refused, .couldNotReach(.hostNotReached(reason: refused)), true),
        (255, sessionRefused, .couldNotReach(.sessionsRefused), false),
    ])
    func sshThatEndsBeforeHelloIsLostAsItsStatusSays(status: Int32, said: String, loss: SessionLoss, doubted: Bool) async {
        let ssh = Self.playing(.init(status: status, said: said))
        let connections = FakeRemoteConnections()

        #expect(await Self.loss(of: Self.attach(through: ssh, connections: connections)) == loss)
        #expect(connections.calls == Self.calls(doubted: doubted))
    }

    /// A signal ends `ssh` before the session spoke: the machine was not reached, for
    /// what `ssh` said last, and the shared connection is in doubt.
    @Test func sshEndedByASignalBeforeHelloDidNotReachTheMachine() async {
        let ssh = Self.playing(.init(status: 0, said: Self.refused, ending: .killed))
        let connections = FakeRemoteConnections()
        let loss = await Self.loss(of: Self.attach(through: ssh, connections: connections))

        #expect(loss == .couldNotReach(.hostNotReached(reason: Self.refused)))
        #expect(connections.calls == Self.calls(doubted: true))
    }

    /// The connection ends before the session spoke and nothing says in time how
    /// `ssh` did: the connection went, the session is not known to be gone, and the
    /// shared connection is in doubt.
    @Test func sshWhoseEndIsNotKnownBeforeHelloLostTheConnection() async {
        let ssh = Self.playing(.init(status: 0, ending: .staysBehindClosedPipes))
        let connections = FakeRemoteConnections()
        let loss = await Self.loss(of: Self.attach(through: ssh, connections: connections))

        #expect(loss == .connectionLost)
        #expect(loss?.saysTheSessionIsGone == false)
        #expect(connections.calls == Self.calls(doubted: true))

        ssh.endWhatStays()
    }

    // MARK: After the session's hello

    /// With 0 the session ended, and with anything else the connection was lost;
    /// only `ssh`'s own failure puts the shared connection in doubt.
    @Test(arguments: [
        (Int32(0), "", SessionLoss.sessionEnded, false),
        (69, "", .connectionLost, false),
        (71, "", .connectionLost, false),
        (255, refused, .connectionLost, true),
        (255, sessionRefused, .connectionLost, false),
    ])
    func sshThatEndsAfterHelloIsASessionEndedOrAConnectionLost(status: Int32, said: String, loss: SessionLoss, doubted: Bool) async throws {
        let ssh = Self.playing(.init(status: status, said: said, bytes: LinkSSH.sessionHello))
        let connections = FakeRemoteConnections()
        let attached = Self.attach(through: ssh, connections: connections)
        let client = try #require(attached as? SessionClient)

        #expect(await Self.loss(of: attached) == loss)
        #expect(client.state.hasSessionHello)
        #expect(connections.calls == Self.calls(doubted: doubted))
    }

    /// A signal ends `ssh` after the session spoke, as when somebody kills it: the
    /// connection is lost, and the shared connection is in doubt.
    @Test func sshEndedByASignalAfterHelloLostTheConnectionAndIsInDoubt() async throws {
        let ssh = Self.playing(.init(status: 0, bytes: LinkSSH.sessionHello, ending: .killed))
        let connections = FakeRemoteConnections()
        let attached = Self.attach(through: ssh, connections: connections)
        let client = try #require(attached as? SessionClient)

        #expect(await Self.loss(of: attached) == .connectionLost)
        #expect(client.state.hasSessionHello)
        #expect(connections.calls == Self.calls(doubted: true))
    }

    /// The connection ends after the session spoke and nothing says in time how
    /// `ssh` did: the connection is lost, and the shared connection is in doubt.
    @Test func sshWhoseEndIsNotKnownAfterHelloLostTheConnectionAndIsInDoubt() async throws {
        let ssh = Self.playing(.init(status: 0, bytes: LinkSSH.sessionHello, ending: .staysBehindClosedPipes))
        let connections = FakeRemoteConnections()
        let attached = Self.attach(through: ssh, connections: connections)
        let client = try #require(attached as? SessionClient)

        #expect(await Self.loss(of: attached) == .connectionLost)
        #expect(client.state.hasSessionHello)
        #expect(connections.calls == Self.calls(doubted: true))

        ssh.endWhatStays()
    }

    // MARK: A tab closed meanwhile

    /// The tab closes while `ssh` runs and the session has not spoken: nothing is
    /// lost, nobody is asked how `ssh` ended, and neither that end nor the time the
    /// session had to say `hello` puts the shared connection in doubt. `ssh` ends at
    /// once when it is let go of, and with its own failure (255): whoever asked how
    /// it ended would put the connection in doubt then and there.
    @Test func tabClosedWhileSSHRunsLosesNothingAndDoubtsNothing() async throws {
        let ssh = Self.playing(.init(status: RemoteStatus.sshFailed, said: Self.refused, ending: .exitsWhenItsInputEnds))
        let connections = FakeRemoteConnections()
        let attached = Self.attach(through: ssh, connections: connections, helloTimeout: .milliseconds(300))

        await waitUntil(timeout: .seconds(20)) { ssh.bridged.count == 1 }

        let carrier = try #require(ssh.bridged.first)

        #expect(SystemByHand.isAlive(carrier.pid))

        attached.close()

        #expect(await carrier.ended.value == .exited(RemoteStatus.sshFailed))

        // Past the time the session had to say `hello`, and time enough for whoever
        // would ask about the end.
        try? await Task.sleep(for: .milliseconds(900))

        #expect(attached.loss == nil)
        #expect(connections.calls == Self.calls(doubted: false))
    }

    // MARK: A Linux machine

    /// A Linux machine's holder is attached to with the line for `sh`, and what
    /// `ssh`'s end says is read as of `zutto-session` there.
    @Test(arguments: [
        (Int32(69), SessionLoss.unreachable),
        (64, .couldNotReach(.agentTooOld(.linux))),
        (127, .couldNotReach(.agentMissing(.linux))),
    ])
    func aLinuxMachinesTabIsAttachedWithTheLineForSh(status: Int32, loss: SessionLoss) async {
        let ssh = Self.playing(.init(status: status))
        let connections = FakeRemoteConnections()
        let arguments = SSHCommandLine(for: Self.linux).attach(Self.socket, of: .tests)

        #expect(await Self.loss(of: Self.attach(through: ssh, connections: connections, on: Self.linux)) == loss)
        #expect(ssh.calls == [.bridge(arguments)])
        #expect(arguments.last?.hasPrefix("sh -c '") == true)
        #expect(arguments.last?.contains(#"exec env ZUTTO_AGENT_KIND=tests "$p" attach "#) == true)
        #expect(connections.calls == Self.calls(doubted: false, on: Self.linux))
    }
}
