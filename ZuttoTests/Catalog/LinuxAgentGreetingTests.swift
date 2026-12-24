//
//  LinuxAgentGreetingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a Linux machine's agent says of itself in its answer to `hello`: its build,
/// which this Zutto needs at least so new (`LinuxAgent.least`), and whether the
/// sessions there end at logout, which the machine's header warns of while nothing
/// else is wrong.
@MainActor
struct LinuxAgentGreetingTests {
    private typealias M = ListedMachineSamples

    // MARK: The build

    @Test func anAgentBelowTheLeastBuildIsTooOld() {
        #expect(LinuxAgent.isTooOld(AgentGreeting(agent: LinuxAgent.least - 1)))
        #expect(!LinuxAgent.isTooOld(AgentGreeting(agent: LinuxAgent.least)))
        #expect(!LinuxAgent.isTooOld(AgentGreeting(agent: LinuxAgent.least + 1)))
        #expect(!LinuxAgent.isTooOld(AgentGreeting()))
    }

    @Test func theGreetingIsWhatHelloSays() {
        var hello = CatalogReply.hello(build: nil, pid: 1, executable: "/usr/local/bin/zutto-session", order: AgentOrder(number: 6, installed: 1), catalog: "")

        #expect(AgentGreeting(hello) == AgentGreeting(agent: 6, endsAtLogout: false))

        hello.endsAtLogout = true

        #expect(AgentGreeting(hello) == AgentGreeting(agent: 6, endsAtLogout: true))
    }

    /// The connection through `ssh` to an agent that answers `hello` with a build
    /// below the least is too old, which nothing tries again by itself; a Mac's
    /// agent is not asked for one.
    @Test(arguments: [
        (RemoteMachine.sample(), LinuxAgent.least - 1, CatalogTrouble?.some(.tooOld)),
        (.sample(), LinuxAgent.least, nil),
        (.sample(), LinuxAgent.least + 3, nil),
        (.sampleMac(), 1, nil),
    ])
    func anAgentThatSaysAnOlderBuildIsTooOld(machine: RemoteMachine, agent: Int, trouble: CatalogTrouble?) async {
        let ssh = LinkSSH(home: "/nonexistent", agentSocket: "", catalog: "")
        let hello = #"{"agent":\#(agent),"catalog":{"min_version":4,"version":4},"daemon":3}"#

        ssh.scripted[DaemonProgram.connectWord] = .init(status: EXIT_SUCCESS, printed: hello)

        let channel = RemoteAgentChannel(machine: machine, ssh: ssh, connections: FakeRemoteConnections(), commands: SSHCommandLine(for: machine), build: .tests, endLimit: .seconds(20))
        let result: Result<ConnectedAgent, CatalogTrouble>

        do throws(CatalogTrouble) {
            result = .success(try await channel.connect())
        } catch {
            result = .failure(error)
        }

        switch (result, trouble) {
        case (.failure(let error), let trouble?):
            #expect(error == trouble)
            #expect(CatalogRetry(after: error, on: .machine(machine.name)) == .never)

        case (.success(let connection), nil):
            #expect(connection.greeting.agent == agent)

        default:
            Issue.record("expected \(String(describing: trouble)), got \(result)")
        }

        channel.disconnect()
    }

    // MARK: The header

    /// Connected, an agent that says its sessions end at logout has the header warn
    /// of it, and a trouble of the connection comes before it; connected again to
    /// one that does not say it, the warning goes.
    @Test func theHeaderWarnsThatTheSessionsEndAtLogout() {
        var state = M.both()

        #expect(M.section(state)?.warning == nil)

        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests, greeting: AgentGreeting(endsAtLogout: true))))
        workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .done(id: 2, revision: 3))))

        let warning = M.section(state)?.warning

        #expect(state.catalog.machines[M.mac]?.phase == .ready)
        #expect(warning?.contains("Sessions on Work end when your last login there ends, Zutto’s own connection included.") == true)
        #expect(warning?.contains("Keeping sessions after logout, and starting at boot") == true)

        state.catalog.machines[M.mac]?.phase = .unreachable(.noReply)

        #expect(M.section(state)?.warning?.contains(CatalogTrouble.noReply.reason) == true)
        #expect(M.section(state)?.warning?.contains("last login") == false)

        state.catalog.machines[M.mac]?.phase = .connecting

        #expect(M.section(state)?.warning == nil)

        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests)))
        state.catalog.machines[M.mac]?.phase = .ready

        #expect(M.section(state)?.warning == nil)
    }
}
