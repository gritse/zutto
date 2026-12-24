//
//  RemoteAgentChannelEndingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the end of `ssh` to a Mac's agent says: the link's statuses before `hello`,
/// an answer that came and refused, which stays what it is, an `ssh` that cannot be
/// started, is ended by a signal or says nothing, and which ends put the shared
/// connection in doubt. What an end after `hello` says is in
/// `RemoteAgentChannelAfterHelloTests`.
@MainActor
struct RemoteAgentChannelEndingTests {
    private static let said = "ssh: connect to host work-mac port 22: Connection refused"

    private func ending(_ status: Int32, printed: String = "", said: String = Self.said) -> (ssh: LinkSSH, connections: FakeRemoteConnections) {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: status, printed: printed, said: said)

        return (ssh, FakeRemoteConnections())
    }

    @Test(arguments: [
        (Int32(127), CatalogTrouble.notInstalled),
        (126, .notInstalled),
        (69, .agentNotRunning),
        (75, .handingOver),
        (76, .handingOver),
        (255, .notReached(said)),
        (77, .linkFailed(status: 77, said: said)),
    ])
    func aLinkThatEndsBeforeHelloSaysWhy(status: Int32, trouble: CatalogTrouble) async {
        let made = ending(status)

        await #expect(throws: trouble) {
            _ = try await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()
        }
    }

    /// An agent that answered and refused is that, whatever the link exits with
    /// after it: not a hand-over.
    @Test func aRefusedHelloIsNotReplacedByTheLinksEnd() async {
        let refusal = #"{"agent":9,"catalog":{"min_version":9,"version":9},"message":"no version of the protocol in common","status":64}"#
        let made = ending(AgentBridge.endedByTheAgent, printed: refusal, said: "")

        await #expect(throws: CatalogTrouble.otherVersion) {
            _ = try await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()
        }
    }

    @Test func sshFailingPutsTheSharedConnectionInDoubt() async {
        let made = ending(RemoteStatus.sshFailed)

        _ = try? await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()

        #expect(made.connections.calls.contains(.doubt(RemoteAgentChannelTests.mac)))
    }

    /// The machine's `sshd` refusing one more session leaves the connection as it is.
    @Test func aSessionRefusedPutsNothingInDoubt() async {
        let made = ending(RemoteStatus.sshFailed, said: "mux_client_request_session: session request failed: Session open refused by peer")

        _ = try? await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()

        #expect(!made.connections.calls.contains(.doubt(RemoteAgentChannelTests.mac)))
    }

    @Test func aMacWhoseSharedConnectionCannotBeMadeIsNotReached() async {
        let connections = FakeRemoteConnections()
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        connections.failures[RemoteAgentChannelTests.mac.id] = .hostNotReached(reason: "Permission denied (publickey)")

        await #expect(throws: CatalogTrouble.notReached("Permission denied (publickey)")) {
            _ = try await RemoteAgentChannelTests.channel(ssh, connections: connections).connect()
        }

        #expect(ssh.calls.isEmpty)
    }

    /// No `ssh` can be started at all: the machine is not reached, for what the
    /// system said, and the shared connection is as good as it was.
    @Test func anSSHThatCannotBeStartedIsNotReached() async {
        let ssh = FakeSSH()
        let connections = FakeRemoteConnections()
        let mac = RemoteAgentChannelTests.mac
        let channel = RemoteAgentChannel(machine: mac, ssh: ssh, connections: connections, commands: SSHCommandLine(for: mac), build: .tests)

        await #expect(throws: CatalogTrouble.notReached("FakeSSH starts no program")) {
            _ = try await channel.connect()
        }

        #expect(ssh.calls == [.bridge(SSHCommandLine(for: mac).connectAgent(of: .tests))])
        #expect(connections.calls == [.whenOpen(mac)])
    }

    /// A signal ends `ssh` before any answer: the machine is not reached, for what
    /// `ssh` said last, and the shared connection is in doubt.
    @Test func aLinkEndedByASignalBeforeHelloIsNotReachedAndInDoubt() async {
        let made = ending(0)

        made.ssh.scripted[DaemonProgram.connectWord]?.ending = .killed

        await #expect(throws: CatalogTrouble.notReached(Self.said)) {
            _ = try await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()
        }

        #expect(made.connections.calls == [.whenOpen(RemoteAgentChannelTests.mac), .doubt(RemoteAgentChannelTests.mac)])
    }

    /// The link ends with 0 and no answer, as it does when its own input ended: that
    /// says nothing, so no answer came, and nothing is in doubt.
    @Test func aLinkThatEndsWithoutAWordBeforeHelloGaveNoAnswer() async {
        let made = ending(SessionExitStatus.done, said: "")

        await #expect(throws: CatalogTrouble.noAnswer) {
            _ = try await RemoteAgentChannelTests.channel(made.ssh, connections: made.connections).connect()
        }

        #expect(made.connections.calls == [.whenOpen(RemoteAgentChannelTests.mac)])
    }

    /// No answer in time while `ssh` is still there: no answer came, how `ssh` ends
    /// is not known in time either, and the shared connection is in doubt.
    @Test func noHelloInTimeFromAnSSHThatStaysGaveNoAnswerAndIsInDoubt() async {
        let made = ending(0, said: "")
        let mac = RemoteAgentChannelTests.mac

        made.ssh.scripted[DaemonProgram.connectWord]?.ending = .staysSilent

        let channel = RemoteAgentChannel(
            machine: mac,
            ssh: made.ssh,
            connections: made.connections,
            commands: SSHCommandLine(for: mac),
            build: .tests,
            helloLimit: .milliseconds(300),
            endLimit: .milliseconds(300)
        )

        await #expect(throws: CatalogTrouble.noAnswer) {
            _ = try await channel.connect()
        }

        #expect(made.connections.calls == [.whenOpen(mac), .doubt(mac)])

        made.ssh.endWhatStays()
    }

    /// Ended because its input did, or not known: nothing said, the handler words it.
    @Test func anEndThatSaysNothingIsNoTrouble() {
        #expect(RemoteAgentChannel.trouble(of: .exited(0), said: "") == nil)
        #expect(RemoteAgentChannel.trouble(of: .unknown, said: "") == nil)
        #expect(RemoteAgentChannel.trouble(of: .cutShort, said: "") == .notReached(""))
    }

    @Test func noRouteToAMacAddsTheLocalNetworkHint() {
        let trouble = CatalogTrouble.notReached("ssh: connect to host 10.6.1.106 port 22: No route to host")

        #expect(trouble.reason.contains("Local Network"))
        #expect(!CatalogTrouble.notReached(Self.said).reason.contains("Local Network"))
    }
}
