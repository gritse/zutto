//
//  RemoteAgentChannelAfterHelloTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the end of `ssh` to a Mac's agent says once the agent had answered `hello`:
/// the connection's lines end with why, or with nothing when the end says nothing,
/// and an end that is `ssh`'s own, or not known in time, puts the shared connection in
/// doubt. The link is played: it prints an agent's answer and ends as the test says
/// (`LinkSSH`).
@MainActor
struct RemoteAgentChannelAfterHelloTests {
    private static let mac = RemoteAgentChannelTests.mac
    private static let said = "ssh: connect to host work-mac port 22: Connection refused"

    /// A channel whose link answers `hello` and then ends as scripted.
    ///
    /// - Parameter said: What `ssh` says on standard error, or `nil` for the suite's
    ///   usual line.
    private func answering(
        then status: Int32,
        said: String? = nil,
        ending: LinkSSH.Scripted.Ending = .exits,
        endLimit: Duration = .seconds(20)
    ) -> (channel: RemoteAgentChannel, ssh: LinkSSH, connections: FakeRemoteConnections) {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let connections = FakeRemoteConnections()

        ssh.scripted[DaemonProgram.connectWord] = .init(status: status, printed: LinkSSH.agentHello(), said: said ?? Self.said, ending: ending)

        let channel = RemoteAgentChannel(machine: Self.mac, ssh: ssh, connections: connections, commands: SSHCommandLine(for: Self.mac), build: .tests, endLimit: endLimit)

        return (channel, ssh, connections)
    }

    /// Every line of a connection, once it ended.
    private func lines(of channel: RemoteAgentChannel) async throws -> [AgentLine] {
        let lines = RemoteAgentChannelTests.Lines(try await channel.connect().lines)

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        return lines.all
    }

    @Test(arguments: [
        (Int32(0), CatalogTrouble?.none, false),
        (69, .agentNotRunning, false),
        (75, .handingOver, false),
        (76, .handingOver, false),
        (127, .notInstalled, false),
        (77, .linkFailed(status: 77, said: said), false),
        (255, .notReached(said), true),
    ])
    func aLinkThatEndsAfterHelloSaysWhyOnTheLines(status: Int32, trouble: CatalogTrouble?, doubted: Bool) async throws {
        let made = answering(then: status)

        #expect(try await lines(of: made.channel) == (trouble.map { [.ended($0)] } ?? []))
        #expect(made.connections.calls == [.whenOpen(Self.mac)] + (doubted ? [.doubt(Self.mac)] : []))
    }

    /// The machine's `sshd` refusing one more session leaves the connection as it is.
    @Test func aSessionRefusedAfterHelloPutsNothingInDoubt() async throws {
        let refused = "mux_client_request_session: session request failed: Session open refused by peer"
        let made = answering(then: RemoteStatus.sshFailed, said: refused)

        #expect(try await lines(of: made.channel) == [.ended(.notReached(refused))])
        #expect(made.connections.calls == [.whenOpen(Self.mac)])
    }

    /// A signal ends `ssh`, as when somebody kills it: the machine is not reached
    /// any more, and the shared connection is in doubt.
    @Test func aLinkEndedByASignalAfterHelloIsNotReachedAndInDoubt() async throws {
        let made = answering(then: 0, ending: .killed)

        #expect(try await lines(of: made.channel) == [.ended(.notReached(Self.said))])
        #expect(made.connections.calls == [.whenOpen(Self.mac), .doubt(Self.mac)])
    }

    /// The connection ends and nothing says in time how `ssh` did: the lines end
    /// without a reason, which the handler words, and the shared connection is in
    /// doubt.
    @Test func anEndNotKnownInTimeSaysNothingAndIsInDoubt() async throws {
        let made = answering(then: 0, ending: .staysBehindClosedPipes, endLimit: .milliseconds(300))

        #expect(try await lines(of: made.channel) == [])
        #expect(made.connections.calls == [.whenOpen(Self.mac), .doubt(Self.mac)])

        made.ssh.endWhatStays()
    }

    /// The handler gives a connection up that answers nothing: the shared connection
    /// is in doubt at once, and the lines end.
    @Test func aConnectionGivenUpIsInDoubtAndEnded() async throws {
        let made = answering(then: 0, said: "", ending: .staysSilent, endLimit: .milliseconds(300))
        let lines = RemoteAgentChannelTests.Lines(try await made.channel.connect().lines)

        #expect(made.connections.calls == [.whenOpen(Self.mac)])

        made.channel.giveUp()

        #expect(made.connections.calls == [.whenOpen(Self.mac), .doubt(Self.mac)])

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        #expect(lines.all == [])

        made.ssh.endWhatStays()
    }
}
