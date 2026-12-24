//
//  CatalogVersionTroubleTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An agent that speaks no version of the catalog's protocol in common with this
/// Zutto: older, as one before 0.1.6 is, or newer. Each is worded with what to
/// update, a Linux machine's older agent as too old, and none is tried again by
/// itself.
@MainActor
struct CatalogVersionTroubleTests {
    /// An agent's answer to this Zutto's `hello`, with its versions: refused, as an
    /// agent refuses a `hello` with no version in common.
    private static func refusal(_ version: CatalogVersion) -> String {
        #"{"agent":6,"catalog":{"min_version":\#(version.minVersion),"version":\#(version.version)},"daemon":3,"message":"no version of the protocol in common","status":64}"#
    }

    @Test(arguments: [
        (RemoteMachine.sampleMac(), CatalogVersion(version: 1, minVersion: 1), CatalogTrouble.olderVersion),
        (.sampleMac(), CatalogVersion(version: 9, minVersion: 9), .otherVersion),
        (.sample(), CatalogVersion(version: 1, minVersion: 1), .tooOld),
        // 0.1.4's and 0.1.5's, which keep no folders.
        (.sampleMac(), CatalogVersion(version: 2, minVersion: 2), .olderVersion),
        (.sample(), CatalogVersion(version: 2, minVersion: 2), .tooOld),
        (.sample(), CatalogVersion(version: 9, minVersion: 9), .otherVersion),
    ])
    func anAgentWithNoVersionInCommonIsOlderOrNewer(machine: RemoteMachine, version: CatalogVersion, trouble: CatalogTrouble) async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: AgentBridge.endedByTheAgent, printed: Self.refusal(version), said: "")

        let channel = RemoteAgentChannel(machine: machine, ssh: ssh, connections: FakeRemoteConnections(), commands: SSHCommandLine(for: machine), build: .tests, endLimit: .seconds(20))

        await #expect(throws: trouble) {
            _ = try await channel.connect()
        }

        #expect(CatalogRetry(after: trouble, on: .machine(machine.name)) == .never)
        #expect(trouble.saysTheMachineIsReached)
    }

    /// An agent that answers with versions it has none in common with, and no
    /// refusal, as one that took a `hello` it should not have, is said the same.
    @Test func anAgentThatAnswersWithAnOlderVersionIsOlder() async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: EXIT_SUCCESS, printed: #"{"agent":6,"catalog":{"min_version":1,"version":1},"daemon":3}"#)

        await #expect(throws: CatalogTrouble.olderVersion) {
            _ = try await RemoteAgentChannelTests.channel(ssh).connect()
        }
    }

    /// An answer that says no catalog versions at all is older than any agent that
    /// keeps a catalog: on Linux, too old.
    @Test(arguments: [(RemoteMachine.sampleMac(), CatalogTrouble.olderVersion), (.sample(), .tooOld)])
    func anAgentThatSaysNoVersionIsOlder(machine: RemoteMachine, trouble: CatalogTrouble) async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")

        ssh.scripted[DaemonProgram.connectWord] = .init(status: EXIT_SUCCESS, printed: #"{"agent":7,"daemon":3}"#)

        let channel = RemoteAgentChannel(machine: machine, ssh: ssh, connections: FakeRemoteConnections(), commands: SSHCommandLine(for: machine), build: .tests, endLimit: .seconds(20))

        await #expect(throws: trouble) {
            _ = try await channel.connect()
        }
    }

    @Test func eachSaysWhatToUpdate() {
        #expect(CatalogTrouble.olderVersion.reason == "Zutto there is older than this one: update Zutto on that Mac and open it once")
        #expect(CatalogTrouble.otherVersion.reason == "Zutto there is newer than this one: update this Zutto")
    }

    /// The least Linux agent is 0.1.6's, the first that keeps folders and one order.
    @Test func theLeastLinuxAgentIsTheFirstThatKeepsFolders() {
        #expect(LinuxAgent.least == 10)
        #expect(CatalogVersion.current == CatalogVersion(version: 4, minVersion: 4))
    }
}
