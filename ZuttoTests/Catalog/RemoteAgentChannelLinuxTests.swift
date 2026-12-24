//
//  RemoteAgentChannelLinuxTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The connection to a Linux machine's agent: what `ssh` is really handed for it, and
/// what its kind makes of an agent's answer and of the end of `ssh`, which a Mac's
/// reads otherwise. `zutto-session` there is played (`LinkSSH`).
@MainActor
struct RemoteAgentChannelLinuxTests {
    private static let linux = RemoteMachine.sample()

    private func channel(printing printed: String = "", then status: Int32 = 0, said: String = "") -> (channel: RemoteAgentChannel, ssh: LinkSSH) {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: status, printed: printed, said: said)

        let channel = RemoteAgentChannel(
            machine: Self.linux,
            ssh: ssh,
            connections: FakeRemoteConnections(),
            commands: SSHCommandLine(for: Self.linux),
            build: .tests,
            endLimit: .seconds(20)
        )

        return (channel, ssh)
    }

    /// One word behind the destination, the line for `sh`, of the tests' kind.
    @Test func aLinuxMachinesAgentIsRunWithTheLineForSh() async throws {
        let made = channel(printing: LinkSSH.agentHello())
        let connected = try await made.channel.connect()
        let arguments = SSHCommandLine(for: Self.linux).connectAgent(of: .tests)

        #expect(connected.greeting.agent == LinuxAgent.least)
        #expect(made.ssh.calls == [.bridge(arguments)])
        #expect(arguments.suffix(3).dropLast() == ["--", "playground"])
        #expect(arguments.last?.hasPrefix("sh -c '") == true)
        #expect(arguments.last?.hasSuffix(#"exec env ZUTTO_AGENT_KIND=tests "$p" connect'"#) == true)

        made.channel.disconnect()
    }

    /// An agent of a build below the least this Zutto takes is too old, though it
    /// answered.
    @Test func anAgentBelowTheLeastBuildIsTooOld() async {
        let made = channel(printing: LinkSSH.agentHello(number: LinuxAgent.least - 1))

        await #expect(throws: CatalogTrouble.tooOld) {
            _ = try await made.channel.connect()
        }
    }

    /// An agent that refuses with older versions of the protocol is too old on Linux,
    /// where a Mac's is an older version.
    @Test func anAgentOfAnOlderProtocolIsTooOld() async {
        let refusal = #"{"agent":5,"catalog":{"min_version":1,"version":1},"message":"no version of the protocol in common","status":64}"#
        let made = channel(printing: refusal, then: AgentBridge.endedByTheAgent)

        await #expect(throws: CatalogTrouble.tooOld) {
            _ = try await made.channel.connect()
        }
    }

    @Test(arguments: [
        (Int32(127), CatalogTrouble.programNotFound),
        (126, .programNotFound),
        (64, .tooOld),
        (75, .handingOver),
        (77, .linkFailed(status: 77, said: "zutto-session: another user's socket")),
    ])
    func aLinuxMachinesLinkThatEndsBeforeHelloSaysWhy(status: Int32, trouble: CatalogTrouble) async {
        let made = channel(then: status, said: "zutto-session: another user's socket")

        await #expect(throws: trouble) {
            _ = try await made.channel.connect()
        }
    }

    /// After `hello` too the end is read as the machine's kind has it.
    @Test func aLinuxMachinesLinkThatEndsAfterHelloSaysWhyOnTheLines() async throws {
        let made = channel(printing: LinkSSH.agentHello(), then: 127)
        let lines = RemoteAgentChannelTests.Lines(try await made.channel.connect().lines)

        await waitUntil(timeout: .seconds(30)) { lines.hasEnded }

        #expect(lines.all == [.ended(.programNotFound)])
    }
}
